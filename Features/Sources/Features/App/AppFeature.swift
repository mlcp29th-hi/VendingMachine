import ComposableArchitecture

/// Shows one screen at a time, matching the machine's own state: not connected or connected.
@Reducer
struct AppFeature {
    @ObservableState
    enum State: Equatable {
        case connect(ConnectFeature.State)
        case login(LoginFeature.State)

        init() {
            self = .connect(ConnectFeature.State())
        }
    }

    enum Action {
        case connect(ConnectFeature.Action)
        case login(LoginFeature.Action)
    }

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .connect(.delegate(.connected)):
                state = .login(LoginFeature.State())
                return .none

            case .connect, .login:
                return .none
            }
        }
        .ifCaseLet(\.connect, action: \.connect) { ConnectFeature() }
        .ifCaseLet(\.login, action: \.login) { LoginFeature() }
    }
}
