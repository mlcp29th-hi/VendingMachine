// 走近通知設定畫面的邏輯：開關通知、選擇重複通知的間隔，
// 打開時要求通知和位置權限，權限不足時說明要去「設定」打開哪一項。

import ComposableArchitecture

/// 讓使用者打開走近通知，並選擇多久可以再通知一次。
@Reducer
struct AlertSettingsFeature {
    @ObservableState
    struct State: Equatable {
        @Shared(.alertsAreOn) var alertsAreOn
        @Shared(.alertRepeatLimit) var repeatLimit
        /// 還沒讀取前是 nil。
        var permissions: Permissions?
        /// iOS 是否可能還在顯示權限詢問視窗。
        var isRequestingPermissions = false

        /// 說明是哪個權限讓通知無法運作。
        var permissionMessage: String? {
            guard alertsAreOn, !isRequestingPermissions, let permissions else { return nil }
            guard permissions.notificationsAreAllowed else {
                return "Allow notifications in Settings to get alerts."
            }
            switch permissions.location {
            case .denied, .whenInUse:
                return "Set location access to “Always” in Settings to get alerts."
            // 尚未決定代表 iOS 還在詢問使用者。
            case .notDetermined, .always:
                return nil
            }
        }
    }

    /// 通知和位置權限的目前狀態。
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

    /// 處理開關、間隔選擇，以及權限的請求和讀取。
    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case let .alertsSwitched(on):
                state.$alertsAreOn.withLock { $0 = on }
                state.isRequestingPermissions = on
                // 立刻通知上層開始偵測。iOS 還在詢問權限時關掉設定畫面，會結束這裡的 effect，
                // 但不能因此讓通知失效。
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
                // 使用者回答前讀到的權限已經過時。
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
