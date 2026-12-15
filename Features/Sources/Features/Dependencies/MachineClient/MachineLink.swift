import Foundation

/// Exchanges commands and replies with one connected machine.
///
/// The machine's replies do not say which command they answer, so a command is sent only after
/// the previous one has been answered.
actor MachineLink {
    private struct Request {
        let id: UUID
        let command: MachineCommand
        /// `nil` once the caller has given up. The reply is still awaited, then discarded.
        var caller: CheckedContinuation<MachineReply, any Error>?
    }

    nonisolated let events: AsyncStream<MachineEvent>
    private let eventContinuation: AsyncStream<MachineEvent>.Continuation
    private let transport: MachineTransport
    private var buffer = LineBuffer()
    private var queue: [Request] = []
    private var awaitingReply: Request?

    init(transport: MachineTransport) {
        self.transport = transport
        (events, eventContinuation) = AsyncStream.makeStream()
        Task { await receive() }
    }

    func send(_ command: MachineCommand) async throws -> MachineReply {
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

    private func sendNext() {
        guard awaitingReply == nil, !queue.isEmpty else { return }
        let request = queue.removeFirst()
        awaitingReply = request
        transport.send(Data("\(request.command.text)\n".utf8))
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
    }

    private func handle(_ reply: MachineReply) {
        if case let .refund(balance) = reply {
            eventContinuation.yield(.refunded(balance: balance))
            return
        }
        guard let request = awaitingReply else { return }
        awaitingReply = nil
        request.caller?.resume(returning: reply)
        sendNext()
    }
}
