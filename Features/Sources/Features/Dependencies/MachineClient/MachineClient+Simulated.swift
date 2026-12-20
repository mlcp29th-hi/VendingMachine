// 存在記憶體裡的模擬販賣機，給 SwiftUI 預覽和沒有藍牙的 iOS 模擬器使用。

import ComposableArchitecture
import Foundation

extension MachineClient {
    /// 存在記憶體裡的販賣機，給預覽和 iOS 模擬器使用，因為模擬器沒有藍牙。
    ///
    /// 因為無法投幣，新帳戶一開始就有 $50。商品 4 永遠賣完，用來看退款的畫面。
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

/// 模擬販賣機的帳戶、登入狀態和出貨，規則仿照韌體。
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

    /// 模擬藍牙往返的延遲。
    func wait() async throws {
        if latency > .zero { try await Task.sleep(for: latency) }
    }

    /// 掃描時永遠只找到一台模擬販賣機。
    func scan() -> AsyncStream<ScanUpdate> {
        AsyncStream { continuation in
            continuation.yield(
                .machines([DiscoveredMachine(id: Self.id, name: "Simulated machine")])
            )
        }
    }

    /// 退款等事件的串流。
    func events() -> AsyncStream<MachineEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: MachineEvent.self)
        state.withValue { $0.events = continuation }
        return stream
    }

    /// 斷線並登出。
    func disconnect() {
        state.withValue {
            $0.loggedIn = nil
            $0.events?.finish()
            $0.events = nil
        }
    }

    /// 註冊並登入，名稱已被使用或帳戶已滿時拒絕。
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

    /// 名稱和 PIN 正確才登入，回傳餘額。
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

    /// 回傳已登入帳戶的餘額，沒登入時拒絕。
    func balance() async throws -> Int {
        try await wait()
        return try state.withValue { state in
            guard let key = state.loggedIn, let account = state.accounts[key] else {
                throw MachineError.refused
            }
            return account.balance
        }
    }

    /// 扣款並開始出貨；出貨中回覆忙碌，商品 4 稍後會退款。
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

    /// 登出。
    func logout() async throws {
        try await wait()
        state.withValue { $0.loggedIn = nil }
    }
}
