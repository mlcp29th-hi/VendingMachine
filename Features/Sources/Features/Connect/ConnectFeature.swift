import ComposableArchitecture

/// Finds nearby vending machines.
@Reducer
struct ConnectFeature {
    @ObservableState
    struct State: Equatable {
        var machines: [DiscoveredMachine] = []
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
                return .none

            case .scanUpdated(.unavailable):
                return .none
            }
        }
    }
}
