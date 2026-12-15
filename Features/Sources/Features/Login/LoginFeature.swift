import ComposableArchitecture

/// Logs in to the connected machine.
@Reducer
struct LoginFeature {
    @ObservableState
    struct State: Equatable {}

    @CasePathable
    enum Delegate: Equatable {
        case disconnectRequested
    }

    enum Action {
        case disconnectTapped
        case delegate(Delegate)
    }

    var body: some ReducerOf<Self> {
        Reduce { _, action in
            switch action {
            case .disconnectTapped:
                return .send(.delegate(.disconnectRequested))
            case .delegate:
                return .none
            }
        }
    }
}
