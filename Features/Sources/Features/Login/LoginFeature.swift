import ComposableArchitecture

/// Logs in to, or registers on, the connected machine.
@Reducer
struct LoginFeature {
    @ObservableState
    struct State: Equatable {
        var name = ""
        var pin = ""

        var canSubmit: Bool {
            Credentials.isValidName(name) && Credentials.isValidPIN(pin)
        }
    }

    @CasePathable
    enum Delegate: Equatable {
        case disconnectRequested
    }

    enum Action: BindableAction {
        case binding(BindingAction<State>)
        case disconnectTapped
        case delegate(Delegate)
    }

    var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { _, action in
            switch action {
            case .disconnectTapped:
                return .send(.delegate(.disconnectRequested))
            case .binding, .delegate:
                return .none
            }
        }
    }
}
