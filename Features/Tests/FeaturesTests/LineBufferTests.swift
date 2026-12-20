// LineBuffer 的測試：封包切在任何位置都能拼出完整的回覆。

import Foundation
import Testing

@testable import Features

struct LineBufferTests {
    /// 把封包依序交給 LineBuffer，回傳解析出的回覆。
    private func replies(from packets: String...) -> [MachineReply] {
        var buffer = LineBuffer()
        return packets
            .flatMap { buffer.append(Data($0.utf8)) }
            .compactMap(MachineReply.init(line:))
    }

    @Test func replySplitAcrossPackets() {
        #expect(replies(from: "OK,BA", "L=50\r\n") == [.balance(50)])
    }

    @Test func lineEndingSplitAcrossPackets() {
        #expect(replies(from: "OK,BAL=50\r", "\n") == [.balance(50)])
    }

    @Test func twoRepliesInOnePacket() {
        #expect(
            replies(from: "OK,BAL=40\r\nREFUND,BAL=50\r\n") == [.balance(40), .refund(balance: 50)]
        )
    }
}
