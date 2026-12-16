import ComposableArchitecture

/// Finds nearby vending machines and connects to the one the user chooses.
@Reducer
struct ConnectFeature {
    @ObservableState
    struct State: Equatable {
        var machines: [DiscoveredMachine] = []
        var problem: BluetoothProblem?
        var connectingID: DiscoveredMachine.ID?
        var notice: Notice?
        /// The name of a machine to connect to as soon as it is found.
        var target: String?
        @Presents var alertSettings: AlertSettingsFeature.State?

        fileprivate var listedTarget: DiscoveredMachine? {
            guard let target else { return nil }
            return machines.first { $0.name == target }
        }

        var problemMessage: String? {
            switch problem {
            case .poweredOff: "Turn on Bluetooth to find vending machines."
            case .unauthorized: "Allow Bluetooth access in Settings to find vending machines."
            case .unsupported: "This device does not support Bluetooth."
            case nil: nil
            }
        }

        /// The machine cannot be found while another phone is connected to it. The app cannot tell
        /// that from a machine that is off or out of range.
        var searchHint: String? {
            problem == nil ? "Don't see your machine? Someone else may be using it." : nil
        }
    }

    enum Notice: Equatable {
        case connectionFailed
        case connectionLost
        case connectionLostDuringPurchase
        /// The machine from the alert was not found.
        case machineNotFound(name: String)
        case releasedWhenIdle
        /// Includes what the shop said about the latest purchase, which the user may have missed.
        case releasedInBackground(purchaseMessage: String?)

        var message: String {
            switch self {
            case .connectionFailed: "Could not connect. Try again."
            case .connectionLost: "Connection to the machine was lost."
            case .connectionLostDuringPurchase:
                "Connection lost during a purchase. It may have gone through. "
                    + "Log in again and check your balance."
            case let .machineNotFound(name): "\(name) was not found. Someone else may be using it."
            case .releasedWhenIdle: "Disconnected because the login screen was not used."
            case let .releasedInBackground(purchaseMessage):
                [purchaseMessage, "Disconnected because you left the app."]
                    .compactMap(\.self)
                    .joined(separator: " ")
            }
        }
    }

    @CasePathable
    enum Delegate: Equatable {
        /// The machine is ready to receive commands.
        case connected
        case alertsSwitched(on: Bool)
    }

    enum Action {
        case task
        /// Looks for the machine with this name, and connects to it without another tap.
        case lookFor(name: String)
        case targetNotFound
        case stopLooking
        case scanUpdated(ScanUpdate)
        case machineTapped(DiscoveredMachine.ID)
        case connected
        case connectionFailed
        case alertSettingsTapped
        case alertSettings(PresentationAction<AlertSettingsFeature.Action>)
        case delegate(Delegate)
    }

    private enum CancelID { case connecting, looking }

    /// Bluetooth itself never gives up on a connection attempt.
    private static let connectionTimeout = Duration.seconds(10)

    /// How long to look for the machine from the alert.
    private static let searchLimit = Duration.seconds(10)

    @Dependency(\.continuousClock) private var clock
    @Dependency(\.machineClient) private var machineClient

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .task:
                return .run { send in
                    for await update in machineClient.scan() {
                        await send(.scanUpdated(update))
                    }
                }

            case let .scanUpdated(.machines(machines)):
                state.machines = machines
                state.problem = nil
                guard let machine = state.listedTarget else { return .none }
                return connect(&state, to: machine.id)

            case let .scanUpdated(.unavailable(problem)):
                state.machines = []
                state.problem = problem
                return stopLooking(&state)

            case let .machineTapped(id):
                return connect(&state, to: id)

            case let .lookFor(name):
                guard state.connectingID == nil else { return .none }
                state.alertSettings = nil
                // Turning Bluetooth on later must not connect by surprise.
                guard state.problem == nil else { return .none }
                state.target = name
                state.notice = nil
                // Not needed if the machine is already listed.
                if let machine = state.listedTarget { return connect(&state, to: machine.id) }
                return .run { send in
                    try await clock.sleep(for: Self.searchLimit)
                    await send(.targetNotFound)
                }
                .cancellable(id: CancelID.looking, cancelInFlight: true)

            case .targetNotFound:
                guard let target = state.target else { return .none }
                state.target = nil
                state.notice = .machineNotFound(name: target)
                return .none

            case .stopLooking:
                return stopLooking(&state)

            case .connected:
                return .merge(
                    .cancel(id: CancelID.connecting),
                    .send(.delegate(.connected))
                )

            case .connectionFailed:
                state.connectingID = nil
                state.notice = .connectionFailed
                return .cancel(id: CancelID.connecting)

            case .alertSettingsTapped:
                state.alertSettings = AlertSettingsFeature.State()
                return .none

            case let .alertSettings(.presented(.delegate(.alertsSwitched(on)))):
                return .send(.delegate(.alertsSwitched(on: on)))

            case .alertSettings, .delegate:
                return .none
            }
        }
        .ifLet(\.$alertSettings, action: \.alertSettings) { AlertSettingsFeature() }
    }
}

extension ConnectFeature {
    /// Ignored while another connection is being made.
    private func connect(_ state: inout State, to id: DiscoveredMachine.ID) -> Effect<Action> {
        guard state.connectingID == nil else { return .none }
        state.connectingID = id
        state.notice = nil
        return .merge(
            stopLooking(&state),
            connecting(to: id)
        )
    }

    private func connecting(to id: DiscoveredMachine.ID) -> Effect<Action> {
        .merge(
            .run { send in
                try await machineClient.connect(id: id)
                await send(.connected)
            } catch: { _, send in
                await send(.connectionFailed)
            },
            .run { send in
                try await clock.sleep(for: Self.connectionTimeout)
                await send(.connectionFailed)
            }
        )
        .cancellable(id: CancelID.connecting)
    }

    private func stopLooking(_ state: inout State) -> Effect<Action> {
        state.target = nil
        return .cancel(id: CancelID.looking)
    }
}
