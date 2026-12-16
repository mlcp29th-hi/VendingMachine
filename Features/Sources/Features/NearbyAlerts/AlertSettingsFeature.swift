import ComposableArchitecture

/// Lets the user turn alerts about a nearby machine on, and choose how often they repeat.
@Reducer
struct AlertSettingsFeature {
    @ObservableState
    struct State: Equatable {
        @Shared(.alertsAreOn) var alertsAreOn
        @Shared(.alertRepeatLimit) var repeatLimit
        /// Unknown until it has been read.
        var permissions: Permissions?
        /// Whether iOS may still be showing its prompts.
        var isRequestingPermissions = false

        /// Tells what keeps the alerts from working.
        var permissionMessage: String? {
            guard alertsAreOn, !isRequestingPermissions, let permissions else { return nil }
            guard permissions.notificationsAreAllowed else {
                return "Allow notifications in Settings to get alerts."
            }
            switch permissions.location {
            case .denied, .whenInUse:
                return "Set location access to “Always” in Settings to get alerts."
            // While it is not determined, iOS is still asking.
            case .notDetermined, .always:
                return nil
            }
        }
    }

    struct Permissions: Equatable {
        var notificationsAreAllowed: Bool
        var location: LocationAccess
    }

    @CasePathable
    enum Delegate: Equatable {
        case alertsSwitched(on: Bool)
    }

    enum Action {
        case alertsSwitched(on: Bool)
        case repeatLimitChosen(RepeatLimit)
        case permissionsRequested
        case checkPermissions
        case permissionsRead(Permissions)
        case delegate(Delegate)
    }

    @Dependency(\.beaconClient) private var beaconClient
    @Dependency(\.notificationClient) private var notificationClient

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case let .alertsSwitched(on):
                state.$alertsAreOn.withLock { $0 = on }
                state.isRequestingPermissions = on
                // Reported at once. Closing the settings while iOS is still asking for permission
                // ends this feature's effects, and must not keep the alerts from working.
                return .merge(
                    .send(.delegate(.alertsSwitched(on: on))),
                    on ? .run { send in
                        _ = await notificationClient.requestAuthorization()
                        await send(.permissionsRequested)
                    } : .none
                )

            case let .repeatLimitChosen(limit):
                state.$repeatLimit.withLock { $0 = limit }
                return .none

            case .permissionsRequested:
                state.isRequestingPermissions = false
                // What was read before the user answered is out of date.
                state.permissions = nil
                return .send(.checkPermissions)

            case .checkPermissions:
                return .run { send in
                    await send(.permissionsRead(Permissions(
                        notificationsAreAllowed: notificationClient.isAuthorized(),
                        location: beaconClient.authorization()
                    )))
                }

            case let .permissionsRead(permissions):
                state.permissions = permissions
                return .none

            case .delegate:
                return .none
            }
        }
    }
}
