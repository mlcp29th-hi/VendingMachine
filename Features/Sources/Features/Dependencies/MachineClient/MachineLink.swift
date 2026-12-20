// 和一台已連線的販賣機交換指令和回覆：一次只送一個指令，2 秒沒回覆就斷線，
// 並把退款通知和斷線當成事件回報。

import Foundation

/// 和一台已連線的販賣機交換指令和回覆。
///
/// 販賣機的回覆不會說是回答哪個指令，所以要等上一個指令收到回覆才送下一個。
/// 回覆沒來或種類不對時就關閉連線，否則晚到的回覆會被當成下一個指令的回答。
actor MachineLink {
    private struct Request {
        let id: UUID
        let command: MachineCommand
        /// 呼叫者放棄後變成 nil，但仍會等回覆，收到後丟掉。
        var caller: CheckedContinuation<MachineReply, any Error>?
    }

    /// 等待回覆的時間上限。
    private static let replyTimeout = Duration.seconds(2)

    nonisolated let events: AsyncStream<MachineEvent>
    private let eventContinuation: AsyncStream<MachineEvent>.Continuation
    private let transport: MachineTransport
    private let clock: any Clock<Duration>
    private var buffer = LineBuffer()
    private var queue: [Request] = []
    private var awaitingReply: Request?
    private var timeout: Task<Void, Never>?
    private var isClosed = false

    init(transport: MachineTransport, clock: any Clock<Duration>) {
        self.transport = transport
        self.clock = clock
        (events, eventContinuation) = AsyncStream.makeStream()
        Task { await receive() }
    }

    /// 把指令排進佇列，輪到時送出，並等它的回覆。
    func send(_ command: MachineCommand) async throws -> MachineReply {
        guard !isClosed else { throw MachineError.disconnected }
        let id = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { caller in
                queue.append(Request(id: id, command: command, caller: caller))
                sendNext()
            }
        } onCancel: {
            Task { await abandon(id) }
        }
    }

    /// 關閉連線：還沒收到回覆的指令都以斷線錯誤結束，並回報斷線事件。
    func disconnect() {
        guard !isClosed else { return }
        isClosed = true
        timeout?.cancel()
        let unanswered = [awaitingReply].compactMap(\.self) + queue
        awaitingReply = nil
        queue = []
        for request in unanswered {
            request.caller?.resume(throwing: MachineError.disconnected)
        }
        transport.disconnect()
        eventContinuation.yield(.disconnected)
        eventContinuation.finish()
    }

    /// 沒有指令在等回覆時，送出佇列中的下一個，並開始計時。
    private func sendNext() {
        guard awaitingReply == nil, !queue.isEmpty else { return }
        let request = queue.removeFirst()
        awaitingReply = request
        transport.send(Data("\(request.command.text)\n".utf8))
        timeout = Task { [clock] in
            do { try await clock.sleep(for: Self.replyTimeout) } catch { return }
            replyTimedOut(request.id)
        }
    }

    /// 等回覆逾時，關閉連線。
    private func replyTimedOut(_ id: UUID) {
        // 回覆可能剛好在時間到時抵達，這時就不用斷線。
        guard awaitingReply?.id == id else { return }
        disconnect()
    }

    /// 呼叫者取消了指令：已送出的仍等回覆再丟掉，還沒送出的直接移出佇列。
    private func abandon(_ id: UUID) {
        if awaitingReply?.id == id {
            awaitingReply?.caller?.resume(throwing: CancellationError())
            awaitingReply?.caller = nil
        } else if let index = queue.firstIndex(where: { $0.id == id }) {
            queue.remove(at: index).caller?.resume(throwing: CancellationError())
        }
    }

    /// 接收封包，拼成一行一行再解析；封包串流結束代表斷線。
    private func receive() async {
        for await packet in transport.received {
            for line in buffer.append(packet) {
                if let reply = MachineReply(line: line) { handle(reply) }
            }
        }
        disconnect()
    }

    /// 處理一個回覆：退款當作事件，其他交給正在等回覆的指令。
    private func handle(_ reply: MachineReply) {
        if case let .refund(balance) = reply {
            eventContinuation.yield(.refunded(balance: balance))
            return
        }
        guard let request = awaitingReply else { return }
        guard request.command.accepts(reply) else { return disconnect() }
        timeout?.cancel()
        awaitingReply = nil
        request.caller?.resume(returning: reply)
        sendNext()
    }
}
