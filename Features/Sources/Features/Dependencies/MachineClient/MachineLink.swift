import Foundation

/// Exchanges commands and replies with one connected machine.
///
/// The machine's replies do not say which command they answer, so a command is sent only after
/// the previous one has been answered. If a reply is missing or of the wrong kind, the link closes,
/// because a late reply would otherwise be taken as the answer to a later command.
actor MachineLink {
    private struct Request {
        let id: UUID
        let command: MachineCommand
        /// `nil` once the caller has given up. The reply is still awaited, then discarded.
        var caller: CheckedContinuation<MachineReply, any Error>?
    }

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

    private func replyTimedOut(_ id: UUID) {
        // The reply may have arrived just as the time ran out.
        guard awaitingReply?.id == id else { return }
        disconnect()
    }

    private func abandon(_ id: UUID) {
        if awaitingReply?.id == id {
            awaitingReply?.caller?.resume(throwing: CancellationError())
            awaitingReply?.caller = nil
        } else if let index = queue.firstIndex(where: { $0.id == id }) {
            queue.remove(at: index).caller?.resume(throwing: CancellationError())
        }
    }

    private func receive() async {
        for await packet in transport.received {
            for line in buffer.append(packet) {
                if let reply = MachineReply(line: line) { handle(reply) }
            }
        }
        disconnect()
    }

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
