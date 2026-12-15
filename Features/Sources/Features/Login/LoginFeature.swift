import ComposableArchitecture

/// Logs in to the connected machine.
@Reducer
struct LoginFeature {
    @ObservableState
    struct State: Equatable {}

    enum Action {}

    var body: some ReducerOf<Self> {
        EmptyReducer()
    }
}
