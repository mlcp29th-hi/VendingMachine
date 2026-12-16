import ComposableArchitecture
import Testing

@testable import Features

struct MachineClientTests {
    private let machine = FakeMachine()
    private let client: MachineClient

    init() {
        let link = MachineLink(transport: machine.transport, clock: TestClock())
        var client = MachineClient()
        client.sendCommands(over: { link })
        self.client = client
    }

    /// Runs a command, answers it once the machine has received something, and returns the result.
    private func run<Value: Sendable>(
        answering reply: String,
        _ command: @escaping @Sendable (MachineClient) async throws -> Value
    ) async throws -> Value {
        let task = Task { [client] in try await command(client) }
        await eventually { !machine.sent.isEmpty }
        machine.reply(reply)
        return try await task.value
    }

    @Test func register() async throws {
        let balance = try await run(answering: "OK,BAL=0\r\n") {
            try await $0.register(name: "bob", pin: "5678")
        }
        #expect(machine.sent == ["REG,BOB,5678\n"])
        #expect(balance == 0)
    }

    @Test func login() async throws {
        let balance = try await run(answering: "OK,BAL=50\r\n") {
            try await $0.login(name: "alice", pin: "1234")
        }
        #expect(machine.sent == ["LOGIN,ALICE,1234\n"])
        #expect(balance == 50)
    }

    @Test func balance() async throws {
        let balance = try await run(answering: "OK,BAL=50\r\n") { try await $0.balance() }
        #expect(machine.sent == ["BAL\n"])
        #expect(balance == 50)
    }

    @Test func buy() async throws {
        let balance = try await run(answering: "OK,BAL=30\r\n") { try await $0.buy(item: 3) }
        #expect(machine.sent == ["BUY,3\n"])
        #expect(balance == 30)
    }

    @Test func logout() async throws {
        try await run(answering: "OK\r\n") { try await $0.logout() }
        #expect(machine.sent == ["LOGOUT\n"])
    }

    @Test(arguments: [
        ("ERR\r\n", MachineError.refused),
        ("ERR,TAKEN\r\n", .nameTaken),
        ("ERR,FULL\r\n", .full),
    ])
    func registrationRefused(reply: String, expected: MachineError) async {
        await #expect(throws: expected) {
            try await run(answering: reply) { try await $0.register(name: "ALICE", pin: "1234") }
        }
    }

    @Test(arguments: [("ERR\r\n", MachineError.refused), ("BUSY\r\n", .busy)])
    func purchaseRefused(reply: String, expected: MachineError) async {
        await #expect(throws: expected) {
            try await run(answering: reply) { try await $0.buy(item: 1) }
        }
    }

    @Test func logoutRefused() async {
        await #expect(throws: MachineError.refused) {
            try await run(answering: "ERR\r\n") { try await $0.logout() }
        }
    }

    @Test func notConnected() async {
        var client = MachineClient()
        client.sendCommands(over: { throw MachineError.disconnected })
        await #expect(throws: MachineError.disconnected) { try await client.balance() }
    }
}
