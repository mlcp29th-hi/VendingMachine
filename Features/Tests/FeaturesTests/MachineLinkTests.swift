import ComposableArchitecture
import Testing

@testable import Features

struct MachineLinkTests {
    private let machine = FakeMachine()
    private let link: MachineLink

    init() {
        link = MachineLink(transport: machine.transport)
    }

    /// Sends a command without waiting for its reply.
    private func start(_ command: MachineCommand) -> Task<MachineReply, any Error> {
        Task { [link] in try await link.send(command) }
    }

    private func recordEvents() -> LockIsolated<[MachineEvent]> {
        let recorded = LockIsolated<[MachineEvent]>([])
        Task { [link] in
            for await event in link.events {
                recorded.withValue { $0.append(event) }
            }
        }
        return recorded
    }

    @Test func twoCommandsIssuedTogether() async throws {
        let balance = start(.balance)
        await eventually { machine.sent == ["BAL\n"] }
        let purchase = start(.buy(item: 1))
        await settle()
        #expect(machine.sent == ["BAL\n"])

        machine.reply("OK,BAL=50\r\n")
        await eventually { machine.sent.count == 2 }
        #expect(machine.sent == ["BAL\n", "BUY,1\n"])
        machine.reply("OK,BAL=40\r\n")

        #expect(try await balance.value == .balance(50))
        #expect(try await purchase.value == .balance(40))
    }

    @Test func refundArrivesWhileWaiting() async throws {
        let events = recordEvents()
        let balance = start(.balance)
        await eventually { machine.sent == ["BAL\n"] }

        machine.reply("REFUND,BAL=50\r\n")
        machine.reply("OK,BAL=50\r\n")

        #expect(try await balance.value == .balance(50))
        await eventually { !events.value.isEmpty }
        #expect(events.value == [.refunded(balance: 50)])
    }

    @Test func waitingRequestIsAbandoned() async throws {
        let balance = start(.balance)
        await eventually { machine.sent == ["BAL\n"] }
        balance.cancel()
        await #expect(throws: CancellationError.self) { try await balance.value }

        let logout = start(.logout)
        await settle()
        #expect(machine.sent == ["BAL\n"])

        machine.reply("OK,BAL=50\r\n")
        await eventually { machine.sent.count == 2 }
        #expect(machine.sent == ["BAL\n", "LOGOUT\n"])
        machine.reply("OK\r\n")
        #expect(try await logout.value == .ok)
    }

    @Test func queuedRequestIsAbandoned() async throws {
        let balance = start(.balance)
        await eventually { machine.sent == ["BAL\n"] }
        let purchase = start(.buy(item: 1))
        await settle()
        purchase.cancel()
        await #expect(throws: CancellationError.self) { try await purchase.value }

        machine.reply("OK,BAL=50\r\n")
        #expect(try await balance.value == .balance(50))
        await settle()
        #expect(machine.sent == ["BAL\n"])
    }
}
