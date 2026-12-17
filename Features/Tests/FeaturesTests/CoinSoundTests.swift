import ComposableArchitecture
import Testing

@testable import Features

@MainActor
struct CoinSoundTests {
    private let plays = LockIsolated(0)

    private func makeStore(
        balance: Int,
        purchase: ShopFeature.Purchase? = nil
    ) -> TestStoreOf<ShopFeature> {
        TestStore(
            initialState: ShopFeature.State(name: "ALICE", balance: balance, purchase: purchase)
        ) {
            ShopFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.soundClient.playCoin = { [plays] in plays.withValue { $0 += 1 } }
        }
    }

    /// Two coins between checks also make one sound.
    @Test(arguments: [10, 20])
    func coinsFoundByOneCheck(balance: Int) async {
        let store = makeStore(balance: 0)
        await store.send(.balanceChecked(balance)) { $0.balance = balance }
        await settle()
        #expect(plays.value == 1)
    }

    @Test func coinsFoundBySeparateChecks() async {
        let store = makeStore(balance: 0)
        await store.send(.balanceChecked(10)) { $0.balance = 10 }
        await store.send(.balanceChecked(20)) { $0.balance = 20 }
        await settle()
        #expect(plays.value == 2)
    }

    @Test func refund() async {
        let store = makeStore(balance: 30, purchase: .dispensing(1))
        await store.send(.refunded(balance: 50)) {
            $0.balance = 50
            $0.purchase = .refunded(1)
        }
        await settle()
        #expect(plays.value == 1)
    }

    /// A lower balance means that the user bought something at the machine.
    @Test(arguments: [(10, 10), (50, 40)])
    func balanceDoesNotRise(shown: Int, checked: Int) async {
        let store = makeStore(balance: shown)
        store.exhaustivity = .off
        await store.send(.balanceChecked(checked))
        #expect(store.state.balance == checked)
        await settle()
        #expect(plays.value == 0)
    }

    @Test func purchase() async {
        let store = makeStore(balance: 50)
        store.dependencies.machineClient.buy = { _ in 40 }
        store.exhaustivity = .off
        await store.send(.itemTapped(3))
        await store.receive(\.purchaseAccepted)
        #expect(store.state.balance == 40)
        await settle()
        #expect(plays.value == 0)
    }

    @Test func refusedPurchaseShowsALowerBalance() async {
        let store = makeStore(balance: 10)
        store.dependencies.machineClient.buy = { _ in throw MachineError.refused }
        store.dependencies.machineClient.balance = { 0 }
        store.exhaustivity = .off
        await store.send(.itemTapped(3))
        await store.receive(\.refusalExplained)
        #expect(store.state.balance == 0)
        await settle()
        #expect(plays.value == 0)
    }

    @Test func refundIsHandledBeforeTheAcceptance() async {
        let store = makeStore(balance: 50, purchase: .buying(1))
        await store.send(.refunded(balance: 50)) { $0.purchase = .refunded(1) }
        await store.send(.purchaseAccepted(item: 1, balance: 30))
        await settle()
        #expect(plays.value == 0)
    }

    @Test func balanceAfterLogin() async {
        let clock = TestClock()
        let store = TestStore(
            initialState: .login(LoginFeature.State(name: "alice", pin: "1234"))
        ) {
            AppFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.machineClient.login = { _, _ in 50 }
            $0.machineClient.balance = { 50 }
            $0.soundClient.playCoin = { [plays] in plays.withValue { $0 += 1 } }
        }
        store.exhaustivity = .off

        await store.send(\.login.loginTapped)
        await store.receive(\.login.delegate.authenticated)
        let checks = await store.send(\.shop.task)
        await clock.advance(by: .seconds(2))
        await store.receive(\.shop.balanceChecked)
        await settle()
        #expect(store.state == .shop(ShopFeature.State(name: "ALICE", balance: 50)))
        #expect(plays.value == 0)
        await checks.cancel()
    }
}
