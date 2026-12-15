import ComposableArchitecture
import Testing

@testable import Features

struct MachineLinkTests {
    private let machine = FakeMachine()
    private let clock = TestClock()
    private let link: MachineLink

    init() {
        link = MachineLink(transport: machine.transport, clock: clock)
    }

    /// Sends a command without waiting for its reply.
    private func start(_ command: MachineCommand) -> Task<MachineReply, any Error> {
        Task { [link] in try await link.send(command) }
    }

    /// The error a command fails with, or `nil` if it succeeds or is still waiting.
    private func failure(of command: Task<MachineReply, any Error>) async -> MachineError? {
        let failure = LockIsolated<MachineError?>(nil)
        Task {
            do { _ = try await command.value } catch {
                failure.setValue(error as? MachineError)
            }
        }
        await eventually { failure.value != nil }
        return failure.value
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

    @Test func purchaseGetsNoReply() async throws {
        let events = recordEvents()
        let purchase = start(.buy(item: 1))
        await eventually { machine.sent == ["BUY,1\n"] }
        await settle()

        await clock.advance(by: .milliseconds(1999))
        await settle()
        #expect(!machine.isDisconnected)

        await clock.advance(by: .milliseconds(1))
        await eventually { machine.isDisconnected }
        #expect(machine.isDisconnected)
        #expect(await failure(of: purchase) == .disconnected)
        await eventually { !events.value.isEmpty }
        #expect(events.value == [.disconnected])
        #expect(machine.sent == ["BUY,1\n"])
    }

    @Test func replyStopsTheTimeout() async throws {
        let balance = start(.balance)
        await eventually { machine.sent == ["BAL\n"] }
        await settle()
        await clock.advance(by: .seconds(1))
        machine.reply("OK,BAL=50\r\n")
        #expect(try await balance.value == .balance(50))

        // The next command gets its own full 2 seconds.
        let logout = start(.logout)
        await eventually { machine.sent.count == 2 }
        await settle()
        await clock.advance(by: .milliseconds(1500))
        await settle()
        #expect(!machine.isDisconnected)
        machine.reply("OK\r\n")
        #expect(try await logout.value == .ok)
    }

    @Test func commandsStillWaitingWhenTheLinkCloses() async throws {
        let balance = start(.balance)
        await eventually { machine.sent == ["BAL\n"] }
        let purchase = start(.buy(item: 1))
        await settle()

        machine.dropConnection()

        #expect(await failure(of: balance) == .disconnected)
        #expect(await failure(of: purchase) == .disconnected)
        #expect(await failure(of: start(.logout)) == .disconnected)
        #expect(machine.sent == ["BAL\n"])
    }

    @Test(arguments: [(MachineCommand.balance, "OK\r\n"), (.logout, "OK,BAL=50\r\n")])
    func replyOfTheWrongKind(command: MachineCommand, reply: String) async throws {
        let request = start(command)
        await eventually { machine.sent.count == 1 }

        machine.reply(reply)

        #expect(await failure(of: request) == .disconnected)
        #expect(machine.isDisconnected)
    }

    @Test func disconnecting() async throws {
        let events = recordEvents()
        await link.disconnect()
        #expect(machine.isDisconnected)
        await eventually { !events.value.isEmpty }
        #expect(events.value == [.disconnected])
    }
}
