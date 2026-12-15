import ComposableArchitecture

/// Shows the logged-in account and the items it can buy.
@Reducer
struct ShopFeature {
    @ObservableState
    struct State: Equatable {
        var name: String
        var balance: Int
    }

    enum Action {}

    var body: some ReducerOf<Self> {
        EmptyReducer()
    }
}
