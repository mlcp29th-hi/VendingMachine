// 模擬販賣機的測試：新帳戶有錢、購買扣款、商品 4 會退款等規則。

import Foundation
import Testing

@testable import Features

struct SimulatedMachineTests {
    private let client = MachineClient.simulated()

    @Test func newAccountHasMoney() async throws {
        #expect(try await client.register(name: "bob", pin: "1234") == 50)
        #expect(try await client.balance() == 50)
    }

    @Test func buyingAnItem() async throws {
        _ = try await client.register(name: "bob", pin: "1234")
        #expect(try await client.buy(item: 1) == 30)
        #expect(try await client.buy(item: 3) == 20)
        #expect(try await client.buy(item: 1) == 0)
        await #expect(throws: MachineError.refused) { try await client.buy(item: 3) }
    }

    @Test(.timeLimit(.minutes(1)))
    func soldOutItemIsRefunded() async throws {
        var events = client.events().makeAsyncIterator()
        _ = try await client.register(name: "bob", pin: "1234")

        #expect(try await client.buy(item: 4) == 40)

        #expect(await events.next() == .refunded(balance: 50))
        #expect(try await client.balance() == 50)
    }

    @Test func loggingBackIn() async throws {
        _ = try await client.register(name: "bob", pin: "1234")
        _ = try await client.buy(item: 1)
        try await client.logout()
        await #expect(throws: MachineError.refused) { try await client.balance() }

        await #expect(throws: MachineError.refused) {
            try await client.login(name: "bob", pin: "9999")
        }
        #expect(try await client.login(name: "BOB", pin: "1234") == 30)
    }

    @Test func nameIsTaken() async throws {
        _ = try await client.register(name: "bob", pin: "1234")
        await #expect(throws: MachineError.nameTaken) {
            try await client.register(name: "BOB", pin: "5678")
        }
    }

    @Test func machineIsFull() async throws {
        for number in 1...8 {
            _ = try await client.register(name: "user\(number)", pin: "1234")
        }
        await #expect(throws: MachineError.full) {
            try await client.register(name: "user9", pin: "1234")
        }
    }

    @Test func machineIsBusyWhileDispensing() async throws {
        let client = MachineClient.simulated(dispensingTime: .seconds(10))
        _ = try await client.register(name: "bob", pin: "1234")
        _ = try await client.buy(item: 1)
        await #expect(throws: MachineError.busy) { try await client.buy(item: 2) }
    }

    @Test func commandsNeedALogin() async {
        await #expect(throws: MachineError.refused) { try await client.buy(item: 1) }
        await #expect(throws: MachineError.refused) { try await client.balance() }
    }
}
