import ComposableArchitecture

/// Shows the logged-in account and the items it can buy.
@Reducer
struct ShopFeature {
    @ObservableState
    struct State: Equatable {
        var name: String
        var balance: Int

        /// The items the balance can pay for.
        var availableItems: [Item] { Item.all.filter { $0.price <= balance } }

        /// How to add money, since the app cannot.
        var hint: String {
            balance == 0
                ? "Insert coins at the machine to add money."
                : "Insert coins at the machine to add more money."
        }
    }

    enum Action {}

    var body: some ReducerOf<Self> {
        EmptyReducer()
    }
}
