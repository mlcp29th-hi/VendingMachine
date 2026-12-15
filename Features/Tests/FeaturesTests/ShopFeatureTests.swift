import ComposableArchitecture
import Testing

@testable import Features

@MainActor
struct ShopFeatureTests {
    @Test func shopScreenOpens() {
        #expect(Item.all.map(\.id) == [1, 2, 3, 4])
        #expect(Item.all.map(\.price) == [10, 10, 20, 20])
    }

    @Test(arguments: [
        (0, []), (9, []), (10, [1, 2]), (19, [1, 2]), (20, [1, 2, 3, 4]), (50, [1, 2, 3, 4]),
    ] as [(Int, [Int])])
    func balanceCoversSomeItems(balance: Int, expected: [Int]) {
        let state = ShopFeature.State(name: "ALICE", balance: balance)
        #expect(state.availableItems.map(\.id) == expected)
    }

    @Test func coinMakesAnItemAffordable() {
        var state = ShopFeature.State(name: "ALICE", balance: 10)
        #expect(state.availableItems.map(\.id) == [1, 2])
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
        }

        let checks = await store.send(.task)
        await clock.advance(by: .milliseconds(1999))
        await clock.advance(by: .milliseconds(1))
        await store.receive(\.balanceChecked) { $0.balance = 10 }
        #expect(store.state.availableItems.map(\.id) == [1, 2])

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
}
