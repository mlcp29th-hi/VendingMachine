// 解析販賣機送來的一行文字，例如 `OK,BAL=50`、`ERR,TAKEN`、`REFUND,BAL=50`。

/// 販賣機送來的一行回覆。
enum MachineReply: Equatable {
    case ok
    case balance(Int)
    case refused
    case nameTaken
    case full
    case busy
    case refund(balance: Int)

    /// 不是販賣機會送的回覆時回傳 nil，例如 HM-10 自己送出的 `AT+...` 訊息。
    init?(line: String) {
        switch line {
        case "OK": self = .ok
        case "ERR": self = .refused
        case "ERR,TAKEN": self = .nameTaken
        case "ERR,FULL": self = .full
        case "BUSY": self = .busy
        default:
            if let balance = Self.number(in: line, after: "OK,BAL=") {
                self = .balance(balance)
            } else if let balance = Self.number(in: line, after: "REFUND,BAL=") {
                self = .refund(balance: balance)
            } else {
                return nil
            }
        }
    }

    /// 讀出前綴後面的數字，只接受 0~9。
    private static func number(in line: String, after prefix: String) -> Int? {
        guard line.hasPrefix(prefix) else { return nil }
        let digits = line.dropFirst(prefix.count)
        // 只用 `Int` 轉換的話也會接受正負號。
        guard digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Int(digits)
    }
}
