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
}
