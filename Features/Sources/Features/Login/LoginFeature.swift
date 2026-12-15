import ComposableArchitecture

/// Logs in to, or registers on, the connected machine.
@Reducer
struct LoginFeature {
    @ObservableState
    struct State: Equatable {
        var name = ""
        var pin = ""
        var isWorking = false
        var message: String?

        var canSubmit: Bool {
            Credentials.isValidName(name) && Credentials.isValidPIN(pin) && !isWorking
        }
    }

    @CasePathable
    enum Delegate: Equatable {
        case disconnectRequested
        case authenticated(name: String, balance: Int)
    }

    enum Action: BindableAction {
        case binding(BindingAction<State>)
        case loginTapped
        case registerTapped
        case loggedIn(balance: Int)
        case failed(MachineError)
        case disconnectTapped
        case delegate(Delegate)
    }

    @Dependency(\.machineClient) private var machineClient

    var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            switch action {
            case .loginTapped:
                return submit(&state) { name, pin in try await machineClient.login(name: name, pin: pin) }

            case .registerTapped:
                return submit(&state) { name, pin in
                    try await machineClient.register(name: name, pin: pin)
                }

            case let .loggedIn(balance):
                // `isWorking` stays set: this screen is replaced by the shop.
                return .send(.delegate(.authenticated(name: state.name.uppercased(), balance: balance)))

            case .failed(.disconnected):
                // The connection event takes the user back to the connection screen.
                return .none

            case let .failed(error):
                state.isWorking = false
                state.message = switch error {
                case .nameTaken: "That name is already in use."
                case .full: "The machine cannot hold more accounts."
                default: "Wrong name or PIN."
                }
                return .none

            case .disconnectTapped:
                return .send(.delegate(.disconnectRequested))
            case .binding, .delegate:
                return .none
            }
        }
    }
}

extension LoginFeature {
    /// Sends one request that answers with the account's balance. Ignored while another is pending.
    private func submit(
        _ state: inout State,
        _ request: @escaping @Sendable (_ name: String, _ pin: String) async throws -> Int
    ) -> Effect<Action> {
        guard state.canSubmit else { return .none }
        state.isWorking = true
        state.message = nil
        let (name, pin) = (state.name, state.pin)
        return .run { send in
            await send(.loggedIn(balance: try await request(name, pin)))
        } catch: { error, send in
            await send(.failed(error as? MachineError ?? .refused))
        }
    }
}
