// 商品畫面的測試：價格與可購買的商品、餘額更新、購買、出貨、退款和被拒絕的購買。

import ComposableArchitecture
import Testing

@testable import Features

@MainActor
struct ShopFeatureTests {
    @Test func shopScreenOpens() {
        #expect(Item.all.map(\.id) == [1, 2, 3, 4])
        #expect(Item.all.map(\.price) == [20, 20, 10, 10])
    }

    @Test(arguments: [
        (0, []), (9, []), (10, [3, 4]), (19, [3, 4]), (20, [1, 2, 3, 4]), (50, [1, 2, 3, 4]),
    ] as [(Int, [Int])])
    func balanceCoversSomeItems(balance: Int, expected: [Int]) {
        let state = ShopFeature.State(name: "ALICE", balance: balance)
        #expect(state.availableItems.map(\.id) == expected)
    }

    @Test func coinMakesAnItemAffordable() {
        var state = ShopFeature.State(name: "ALICE", balance: 10)
        #expect(state.availableItems.map(\.id) == [3, 4])
        state.balance = 20
        #expect(state.availableItems.map(\.id) == [1, 2, 3, 4])
    }

    @Test func newAccountWithNoMoney() {
        let state = ShopFeature.State(name: "BOB", balance: 0)
        #expect(state.hint == "Insert coins at the machine to add money.")
        #expect(state.availableItems.isEmpty)
    }

    @Test func coinInsertedAtTheMachine() async {
        let clock = TestClock()
        let store = TestStore(initialState: ShopFeature.State(name: "ALICE", balance: 0)) {
            ShopFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.machineClient.balance = { 10 }
            $0.soundClient.playCoin = {}
        }

        let checks = await store.send(.task)
        await clock.advance(by: .milliseconds(1999))
        await clock.advance(by: .milliseconds(1))
        await store.receive(\.balanceChecked) { $0.balance = 10 }
        #expect(store.state.availableItems.map(\.id) == [3, 4])

        await clock.advance(by: .seconds(2))
        await store.receive(\.balanceChecked)
        await checks.cancel()
    }

    @Test func lostConnectionLeavesTheScreenToTheConnectionEvent() async {
        let clock = TestClock()
        let store = TestStore(initialState: ShopFeature.State(name: "ALICE", balance: 50)) {
            ShopFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.machineClient.balance = { throw MachineError.disconnected }
        }

        let checks = await store.send(.task)
        await clock.advance(by: .seconds(2))
        await store.receive(\.balanceCheckFailed)
        await settle()
        await checks.cancel()
    }

    /// 建立一個商品畫面的 store，可以指定餘額、購買狀態、時鐘和購買的結果。
    private func makeStore(
        balance: Int,
        purchase: ShopFeature.Purchase? = nil,
        clock: TestClock<Duration> = TestClock(),
        buy: @escaping @Sendable (Int) async throws -> Int = { _ in 0 }
    ) -> TestStoreOf<ShopFeature> {
        TestStore(
            initialState: ShopFeature.State(name: "ALICE", balance: balance, purchase: purchase)
        ) {
            ShopFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.machineClient.buy = buy
        }
    }

    @Test func purchaseSucceeds() async {
        let clock = TestClock()
        let store = makeStore(balance: 50, clock: clock) { item in
            #expect(item == 3)
            return 40
        }

        await store.send(.itemTapped(3)) { $0.purchase = .buying(3) }
        await store.receive(\.purchaseAccepted) {
            $0.balance = 40
            $0.purchase = .dispensing(3)
        }
        #expect(store.state.purchaseMessage == "Item 3 is being dispensed.")

        await clock.advance(by: .seconds(4))
        await store.receive(\.dispensingFinished) { $0.purchase = nil }
    }

    @Test func dispensingMessageEnds() async {
        let clock = TestClock()
        let store = makeStore(balance: 50, clock: clock) { _ in 40 }
        await store.send(.itemTapped(3)) { $0.purchase = .buying(3) }
        await store.receive(\.purchaseAccepted) {
            $0.balance = 40
            $0.purchase = .dispensing(3)
        }

        await clock.advance(by: .milliseconds(3999))
        #expect(store.state.purchase == .dispensing(3))
        #expect(!store.state.canBuy(Item.all[0]))

        await clock.advance(by: .milliseconds(1))
        await store.receive(\.dispensingFinished) { $0.purchase = nil }
        #expect(store.state.purchaseMessage == nil)
        #expect(store.state.canBuy(Item.all[0]))
    }

    @Test(arguments: [ShopFeature.Purchase.buying(1), .dispensing(1)])
    func tapDuringAPurchase(purchase: ShopFeature.Purchase) async {
        let requests = LockIsolated(0)
        let store = makeStore(balance: 50, purchase: purchase) { _ in
            requests.withValue { $0 += 1 }
            return 0
        }

        #expect(!store.state.canBuy(Item.all[1]))
        await store.send(.itemTapped(2))
        await settle()
        #expect(requests.value == 0)
    }

    @Test func tapOnAnItemThatCostsTooMuch() async {
        let requests = LockIsolated(0)
        let store = makeStore(balance: 10) { _ in
            requests.withValue { $0 += 1 }
            return 0
        }

        #expect(store.state.canBuy(Item.all[2]))
        #expect(!store.state.canBuy(Item.all[0]))
        await store.send(.itemTapped(1))
        await settle()
        #expect(requests.value == 0)
    }

    @Test func balanceResultWhileBuyingIsIgnored() async {
        let store = makeStore(balance: 40, purchase: .buying(1))
        await store.send(.balanceChecked(50))
        #expect(store.state.balance == 40)
    }

    @Test func soldOutItem() async {
        let store = makeStore(balance: 50) { _ in 30 }
        store.dependencies.soundClient.playCoin = {}
        await store.send(.itemTapped(1)) { $0.purchase = .buying(1) }
        await store.receive(\.purchaseAccepted) {
            $0.balance = 30
            $0.purchase = .dispensing(1)
        }

        await store.send(.refunded(balance: 50)) {
            $0.balance = 50
            $0.purchase = .refunded(1)
        }
        #expect(
            store.state.purchaseMessage == "Item 1 could not be dispensed. Your money was refunded."
        )
        #expect(store.state.canBuy(Item.all[0]))
    }

    @Test func refundIsHandledBeforeTheAcceptance() async {
        let (gate, openGate) = AsyncStream.makeStream(of: Void.self)
        let store = makeStore(balance: 50) { _ in
            for await _ in gate { break }
            return 30
        }
        await store.send(.itemTapped(1)) { $0.purchase = .buying(1) }

        await store.send(.refunded(balance: 50)) { $0.purchase = .refunded(1) }
        openGate.yield()
        await store.receive(\.purchaseAccepted)

        #expect(store.state.balance == 50)
        #expect(store.state.purchase == .refunded(1))
    }

    @Test func machineIsBusy() async {
        let store = makeStore(balance: 50) { _ in throw MachineError.busy }
        await store.send(.itemTapped(1)) { $0.purchase = .buying(1) }
        await store.receive(\.purchaseFailed) { $0.purchase = .busy }
        #expect(store.state.purchaseMessage == "The machine is busy. Try again.")
        #expect(store.state.balance == 50)
        #expect(store.state.canBuy(Item.all[0]))
    }

    @Test func balanceIsTooLow() async {
        let store = makeStore(balance: 10) { _ in throw MachineError.refused }
        store.dependencies.machineClient.balance = { 0 }

        await store.send(.itemTapped(3)) { $0.purchase = .buying(3) }
        await store.receive(\.purchaseFailed) { $0.purchase = nil }
        await store.receive(\.refusalExplained) {
            $0.balance = 0
            $0.purchase = .notEnoughMoney
        }
        #expect(store.state.purchaseMessage == "Not enough money.")
    }
}
