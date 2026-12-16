import ComposableArchitecture
import Foundation

extension MachineClient {
    /// A machine kept in memory, for previews and the iOS Simulator, which has no Bluetooth.
    ///
    /// New accounts start with $50, because coins cannot be inserted. Item 4 is always sold out,
    /// so that the refund can be seen.
    static func simulated(
        latency: Duration = .zero,
        dispensingTime: Duration = .zero,
        refundDelay: Duration = .zero
    ) -> MachineClient {
        let machine = SimulatedMachine(
            latency: latency,
            dispensingTime: dispensingTime,
            refundDelay: refundDelay
        )
        return MachineClient(
            scan: { machine.scan() },
            connect: { _ in try await machine.wait() },
            disconnect: { machine.disconnect() },
            events: { machine.events() },
            register: { try await machine.register(name: $0, pin: $1) },
            login: { try await machine.login(name: $0, pin: $1) },
            balance: { try await machine.balance() },
            buy: { try await machine.buy(item: $0) },
            logout: { try await machine.logout() }
        )
    }
}

private final class SimulatedMachine: Sendable {
    private struct Account {
        var pin: String
        var balance: Int
    }

    private struct State {
        var accounts: [String: Account] = [:]
        var loggedIn: String?
        var busyUntil: ContinuousClock.Instant?
        var events: AsyncStream<MachineEvent>.Continuation?
    }

    private static let id = UUID()
    private static let startingBalance = 50
    private static let maxAccounts = 8
    private static let soldOutItem = 4

    private let state = LockIsolated(State())
    private let latency: Duration
    private let dispensingTime: Duration
    private let refundDelay: Duration

    init(latency: Duration, dispensingTime: Duration, refundDelay: Duration) {
        self.latency = latency
        self.dispensingTime = dispensingTime
        self.refundDelay = refundDelay
    }

    func wait() async throws {
        if latency > .zero { try await Task.sleep(for: latency) }
    }

    func scan() -> AsyncStream<ScanUpdate> {
        AsyncStream { continuation in
            continuation.yield(
                .machines([DiscoveredMachine(id: Self.id, name: "Simulated machine")])
            )
        }
    }

    func events() -> AsyncStream<MachineEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: MachineEvent.self)
        state.withValue { $0.events = continuation }
        return stream
    }

    func disconnect() {
        state.withValue {
            $0.loggedIn = nil
            $0.events?.finish()
            $0.events = nil
        }
    }

    func register(name: String, pin: String) async throws -> Int {
        try await wait()
        guard Credentials.isValidName(name), Credentials.isValidPIN(pin) else {
            throw MachineError.refused
        }
        let key = name.uppercased()
        return try state.withValue { state in
            guard state.accounts[key] == nil else { throw MachineError.nameTaken }
            guard state.accounts.count < Self.maxAccounts else { throw MachineError.full }
            state.accounts[key] = Account(pin: pin, balance: Self.startingBalance)
            state.loggedIn = key
            return Self.startingBalance
        }
    }

    func login(name: String, pin: String) async throws -> Int {
        try await wait()
        let key = name.uppercased()
        return try state.withValue { state in
            guard let account = state.accounts[key], account.pin == pin else {
                throw MachineError.refused
            }
            state.loggedIn = key
            return account.balance
        }
    }

    func balance() async throws -> Int {
        try await wait()
        return try state.withValue { state in
            guard let key = state.loggedIn, let account = state.accounts[key] else {
                throw MachineError.refused
            }
            return account.balance
        }
    }

    func buy(item id: Int) async throws -> Int {
        try await wait()
        let (key, item, balance) = try state.withValue { state in
            guard
                let key = state.loggedIn, var account = state.accounts[key],
                let item = Item.all.first(where: { $0.id == id }),
                account.balance >= item.price
            else { throw MachineError.refused }
            if let busyUntil = state.busyUntil, .now < busyUntil { throw MachineError.busy }

            account.balance -= item.price
            state.accounts[key] = account
            state.busyUntil = .now + dispensingTime
            return (key, item, account.balance)
        }
        if item.id == Self.soldOutItem {
            Task {
                try await Task.sleep(for: refundDelay)
                state.withValue { state in
                    guard var account = state.accounts[key] else { return }
                    account.balance += item.price
                    state.accounts[key] = account
                    state.events?.yield(.refunded(balance: account.balance))
                }
            }
        }
        return balance
    }

    func logout() async throws {
        try await wait()
        state.withValue { $0.loggedIn = nil }
    }
}
