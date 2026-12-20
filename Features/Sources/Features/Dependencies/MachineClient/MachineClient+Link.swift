// 把 MachineClient 的各個指令接到 MachineLink：送出指令、把回覆轉成餘額或錯誤。

extension MachineClient {
    /// 透過連線把指令送給已連線的販賣機。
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
    /// 送出指令，回傳回覆中的餘額；被拒絕時丟出對應的錯誤。
    fileprivate func balance(after command: MachineCommand) async throws -> Int {
        let reply = try await send(command)
        try reply.throwIfRefused()
        // MachineLink 在這裡只會接受餘額或拒絕的回覆，其他情況當作斷線。
        guard case let .balance(balance) = reply else { throw MachineError.disconnected }
        return balance
    }
}

extension MachineReply {
    /// 回覆是拒絕時丟出對應的錯誤。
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
