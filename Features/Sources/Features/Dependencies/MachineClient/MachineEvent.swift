// 販賣機或連線主動回報的事件。

/// 不是回答指令，而是販賣機或連線主動回報的事。
enum MachineEvent: Equatable {
    case refunded(balance: Int)
    case disconnected
}
