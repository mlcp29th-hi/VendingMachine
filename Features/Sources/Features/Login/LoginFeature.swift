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
        /// The user has entered nothing for a while, so others should get the machine.
        case idleTimedOut
    }

    enum Action: BindableAction {
        case task
        case binding(BindingAction<State>)
        case loginTapped
        case registerTapped
        case loggedIn(balance: Int)
        case failed(MachineError)
        case disconnectTapped
        case delegate(Delegate)
    }

    enum CancelID { case idleTimer }

    /// How long the screen keeps the machine from others without any input.
    private static let idleLimit = Duration.seconds(30)

    @Dependency(\.continuousClock) private var clock
    @Dependency(\.machineClient) private var machineClient

    var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            switch action {
            case .task, .binding:
                return restartIdleTimer(state)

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
                return restartIdleTimer(state)

            case .disconnectTapped:
                return .send(.delegate(.disconnectRequested))

            case .delegate:
                return .none
            }
        }
    }
}

extension LoginFeature {
    /// Does nothing during an attempt, so that a pending request is never cut off.
    private func restartIdleTimer(_ state: State) -> Effect<Action> {
        guard !state.isWorking else { return .none }
        return .run { send in
            try await clock.sleep(for: Self.idleLimit)
            await send(.delegate(.idleTimedOut))
        }
        .cancellable(id: CancelID.idleTimer, cancelInFlight: true)
    }

    /// Sends one request that answers with the account's balance. Ignored while another is pending.
    private func submit(
        _ state: inout State,
        _ request: @escaping @Sendable (_ name: String, _ pin: String) async throws -> Int
    ) -> Effect<Action> {
        guard state.canSubmit else { return .none }
        state.isWorking = true
        state.message = nil
        let (name, pin) = (state.name, state.pin)
        return .merge(
            .cancel(id: CancelID.idleTimer),
            .run { send in
                await send(.loggedIn(balance: try await request(name, pin)))
            } catch: { error, send in
                await send(.failed(error as? MachineError ?? .refused))
            }
        )
    }
}
