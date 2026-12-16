import ComposableArchitecture

/// Lets the user turn alerts about a nearby machine on, and choose how often they repeat.
@Reducer
struct AlertSettingsFeature {
    @ObservableState
    struct State: Equatable {
        @Shared(.alertsAreOn) var alertsAreOn
        @Shared(.alertRepeatLimit) var repeatLimit
    }

    @CasePathable
    enum Delegate: Equatable {
        case alertsSwitched(on: Bool)
    }

    enum Action {
        case alertsSwitched(on: Bool)
        case repeatLimitChosen(RepeatLimit)
        case delegate(Delegate)
    }

    @Dependency(\.notificationClient) private var notificationClient

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case let .alertsSwitched(on):
                state.$alertsAreOn.withLock { $0 = on }
                // Reported at once. Closing the settings while iOS is still asking for permission
                // ends this feature's effects, and must not keep the alerts from working.
                return .merge(
                    .send(.delegate(.alertsSwitched(on: on))),
                    on ? .run { _ in _ = await notificationClient.requestAuthorization() } : .none
                )

            case let .repeatLimitChosen(limit):
                state.$repeatLimit.withLock { $0 = limit }
                return .none

            case .delegate:
                return .none
            }
        }
    }
}
