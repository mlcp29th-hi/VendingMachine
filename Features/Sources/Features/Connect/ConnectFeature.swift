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
    }

    enum Action {
        case task
        /// Looks for the machine with this name, and connects to it without another tap.
        case lookFor(name: String)
        case scanUpdated(ScanUpdate)
        case machineTapped(DiscoveredMachine.ID)
        case connected
        case connectionFailed
        case delegate(Delegate)
    }

    private enum CancelID { case connecting }

    /// Bluetooth itself never gives up on a connection attempt.
    private static let connectionTimeout = Duration.seconds(10)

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
                return connectToTarget(&state)

            case let .scanUpdated(.unavailable(problem)):
                state.machines = []
                state.problem = problem
                return .none

            case let .machineTapped(id):
                return connect(&state, to: id)

            case let .lookFor(name):
                guard state.connectingID == nil else { return .none }
                state.target = name
                state.notice = nil
                return connectToTarget(&state)

            case .connected:
                return .merge(
                    .cancel(id: CancelID.connecting),
                    .send(.delegate(.connected))
                )

            case .connectionFailed:
                state.connectingID = nil
                state.notice = .connectionFailed
                return .cancel(id: CancelID.connecting)

            case .delegate:
                return .none
            }
        }
    }
}

extension ConnectFeature {
    /// Ignored while another connection is being made.
    private func connect(_ state: inout State, to id: DiscoveredMachine.ID) -> Effect<Action> {
        guard state.connectingID == nil else { return .none }
        state.connectingID = id
        state.notice = nil
        state.target = nil
        return .merge(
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

    private func connectToTarget(_ state: inout State) -> Effect<Action> {
        guard
            let target = state.target,
            let machine = state.machines.first(where: { $0.name == target })
        else { return .none }
        return connect(&state, to: machine.id)
    }
}
