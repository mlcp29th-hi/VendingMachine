/// A request the vending machine understands.
enum MachineCommand: Equatable {
    case register(name: String, pin: String)
    case login(name: String, pin: String)
    case balance
    case buy(item: Int)
    case logout

    var text: String {
        switch self {
        // The machine stores names in uppercase.
        case let .register(name, pin): "REG,\(name.uppercased()),\(pin)"
        case let .login(name, pin): "LOGIN,\(name.uppercased()),\(pin)"
        case .balance: "BAL"
        case let .buy(item): "BUY,\(item)"
        case .logout: "LOGOUT"
        }
    }

    /// Whether the reply can be an answer to this command.
    func accepts(_ reply: MachineReply) -> Bool {
        switch reply {
        case .ok: self == .logout
        case .balance: self != .logout
        case .refused, .nameTaken, .full, .busy: true
        case .refund: false
        }
    }
}
