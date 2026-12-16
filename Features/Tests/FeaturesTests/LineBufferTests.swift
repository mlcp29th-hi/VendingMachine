import Foundation
import Testing

@testable import Features

struct LineBufferTests {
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
