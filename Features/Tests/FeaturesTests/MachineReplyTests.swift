// MachineReply 的測試：認得販賣機的每種回覆，忽略其他文字和格式錯誤的餘額。

import Testing

@testable import Features

struct MachineReplyTests {
    @Test(arguments: [
        ("OK", MachineReply.ok),
        ("OK,BAL=0", .balance(0)),
        ("OK,BAL=9999", .balance(9999)),
        ("ERR", .refused),
        ("ERR,TAKEN", .nameTaken),
        ("ERR,FULL", .full),
        ("BUSY", .busy),
        ("REFUND,BAL=50", .refund(balance: 50)),
    ])
    func knownReply(line: String, expected: MachineReply) {
        #expect(MachineReply(line: line) == expected)
    }

    @Test(arguments: ["AT+NOTI1ERR", "AT+NOTI1", ""])
    func unknownText(line: String) {
        #expect(MachineReply(line: line) == nil)
    }

    @Test(arguments: ["OK,BAL=abc", "OK,BAL=", "OK,BAL=-5", "OK,BAL=+5", "REFUND,BAL=abc"])
    func malformedBalance(line: String) {
        #expect(MachineReply(line: line) == nil)
    }
}
