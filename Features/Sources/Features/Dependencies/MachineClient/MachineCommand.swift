// app 送給販賣機的指令，以及每個指令可以接受哪些回覆。指令格式和韌體的 bt.h 相同。

/// 販賣機看得懂的指令。
enum MachineCommand: Equatable {
    case register(name: String, pin: String)
    case login(name: String, pin: String)
    case balance
    case buy(item: Int)
    case logout

    /// 實際送出的文字，不含行尾的換行。
    var text: String {
        switch self {
        // 販賣機用大寫儲存名稱。
        case let .register(name, pin): "REG,\(name.uppercased()),\(pin)"
        case let .login(name, pin): "LOGIN,\(name.uppercased()),\(pin)"
        case .balance: "BAL"
        case let .buy(item): "BUY,\(item)"
        case .logout: "LOGOUT"
        }
    }

    /// 這個回覆是否可能是這個指令的回答。
    func accepts(_ reply: MachineReply) -> Bool {
        switch reply {
        case .ok: self == .logout
        case .balance: self != .logout
        case .refused, .nameTaken, .full, .busy: true
        case .refund: false
        }
    }
}
