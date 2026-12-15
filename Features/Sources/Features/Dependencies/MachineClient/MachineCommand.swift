/// A request the vending machine understands.
enum MachineCommand: Equatable {
    case balance
    case buy(item: Int)
    case logout

    var text: String {
        switch self {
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
