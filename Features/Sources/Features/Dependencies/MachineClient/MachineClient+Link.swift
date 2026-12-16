extension MachineClient {
    /// Sends the commands over the link to the connected machine.
    mutating func sendCommands(
        over link: @escaping @Sendable () async throws -> MachineLink
    ) {
        register = { try await link().balance(after: .register(name: $0, pin: $1)) }
        login = { try await link().balance(after: .login(name: $0, pin: $1)) }
        balance = { try await link().balance(after: .balance) }
        buy = { try await link().balance(after: .buy(item: $0)) }
        logout = { try await link().send(.logout).throwIfRefused() }
    }
}

extension MachineLink {
    fileprivate func balance(after command: MachineCommand) async throws -> Int {
        let reply = try await send(command)
        try reply.throwIfRefused()
        // The link accepts only a balance or a refusal here.
        guard case let .balance(balance) = reply else { throw MachineError.disconnected }
        return balance
    }
}

extension MachineReply {
    fileprivate func throwIfRefused() throws {
        switch self {
        case .refused: throw MachineError.refused
        case .nameTaken: throw MachineError.nameTaken
        case .full: throw MachineError.full
        case .busy: throw MachineError.busy
        case .ok, .balance, .refund: break
        }
    }
}
