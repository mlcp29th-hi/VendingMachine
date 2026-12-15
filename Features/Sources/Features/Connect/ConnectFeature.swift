import ComposableArchitecture

/// Finds nearby vending machines.
@Reducer
struct ConnectFeature {
    @ObservableState
    struct State: Equatable {
        var machines: [DiscoveredMachine] = []
        var problem: BluetoothProblem?

        var problemMessage: String? {
            switch problem {
            case .poweredOff: "Turn on Bluetooth to find vending machines."
            case .unauthorized: "Allow Bluetooth access in Settings to find vending machines."
            case .unsupported: "This device does not support Bluetooth."
            case nil: nil
            }
        }
    }

    enum Action {
        case task
        case scanUpdated(ScanUpdate)
    }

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
                return .none

            case let .scanUpdated(.unavailable(problem)):
                state.machines = []
                state.problem = problem
                return .none
            }
        }
    }
}
