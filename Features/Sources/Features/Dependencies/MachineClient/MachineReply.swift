/// One line sent by the vending machine.
enum MachineReply: Equatable {
    case ok
    case balance(Int)
    case refused
    case nameTaken
    case full
    case busy
    case refund(balance: Int)

    /// Returns `nil` when the line is not a reply the machine is known to send.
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

    private static func number(in line: String, after prefix: String) -> Int? {
        guard line.hasPrefix(prefix) else { return nil }
        let digits = line.dropFirst(prefix.count)
        // `Int` alone would also accept a sign.
        guard digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Int(digits)
    }
}
