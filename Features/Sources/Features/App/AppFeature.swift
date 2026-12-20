// App 的最上層 reducer：決定現在顯示哪個畫面（連線、登入、商品），
// 並處理跨畫面的事：連線中斷、進入背景後釋放販賣機、走近通知。

import ComposableArchitecture

/// 一次只顯示一個畫面，對應販賣機那端的狀態：沒連線、已連線未登入、已登入。
@Reducer
struct AppFeature {
    @ObservableState
    enum State: Equatable {
        case connect(ConnectFeature.State)
        case login(LoginFeature.State)
        case shop(ShopFeature.State)

        init() {
            self = .connect(ConnectFeature.State())
        }
    }

    enum Action {
        case connect(ConnectFeature.Action)
        case login(LoginFeature.Action)
        case shop(ShopFeature.Action)
        case machineEvent(MachineEvent)
        /// app 一啟動就送一次。iOS 可能在背景啟動 app，這時沒有任何畫面。
        case appLaunched
        case beaconEvent(BeaconEvent)
        case alertTapped
        /// app 不在畫面上時，使用者走到了販賣機旁。
        case arrivedWhileAway
        case enteredBackground
        case becameActive
        /// 如果 app 仍在背景、也沒有事要做，就斷線釋放販賣機。
        case releaseCheck
    }

    static let machineLoggedOutMessage = "The machine logged you out. Log in again."

    private enum CancelID { case events, releaseChecks, beacon }

    /// 使用者離開 app 後，連線還保留多久。
    private static let backgroundLimit = Duration.seconds(5)

    /// 還不能斷線時（例如正在購買），隔多久再檢查一次。
    private static let releaseCheckInterval = Duration.seconds(1)

    @Dependency(\.backgroundTime) private var backgroundTime
    @Dependency(\.beaconClient) private var beaconClient
    @Dependency(\.continuousClock) private var clock
    @Dependency(\.date) private var date
    @Dependency(\.machineClient) private var machineClient
    @Dependency(\.notificationClient) private var notificationClient

    /// 處理各畫面送上來的 delegate 事件，切換畫面，並把動作轉給目前畫面的 reducer。
    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .connect(.delegate(.connected)):
                // 連線開始時也要記錄：連線中被關掉的 app 來不及記錄連線結束的時間。
                restartQuietPeriod()
                state = .login(LoginFeature.State())
                return .run { send in
                    for await event in machineClient.events() {
                        await send(.machineEvent(event))
                    }
                }
                .cancellable(id: CancelID.events, cancelInFlight: true)

            case let .connect(.delegate(.alertsSwitched(on))):
                return on ? watchForBeacon() : stopWatchingForBeacon()

            case .login(.delegate(.disconnectRequested)):
                return release(&state)

            case .login(.delegate(.idleTimedOut)):
                return release(&state, notice: .releasedWhenIdle)

            case .machineEvent(.disconnected):
                // 還在等回覆的購買，可能已經扣款，也可能沒有。
                var notice = ConnectFeature.Notice.connectionLost
                if case let .shop(shop) = state, case .buying = shop.purchase {
                    notice = .connectionLostDuringPurchase
                }
                state = .connect(ConnectFeature.State(notice: notice))
                restartQuietPeriod()
                return .merge(
                    .cancel(id: CancelID.events),
                    .cancel(id: LoginFeature.CancelID.idleTimer)
                )

            case let .login(.delegate(.authenticated(name, balance))):
                state = .shop(ShopFeature.State(name: name, balance: balance))
                return .cancel(id: LoginFeature.CancelID.idleTimer)

            case .shop(.delegate(.loggedOut)):
                return release(&state)

            case .shop(.delegate(.machineLoggedOut)):
                state = .login(LoginFeature.State(message: Self.machineLoggedOutMessage))
                return .cancel(id: ShopFeature.CancelID.balanceChecks)

            case let .machineEvent(.refunded(balance)):
                guard case .shop = state else { return .none }
                return .send(.shop(.refunded(balance: balance)))

            case .appLaunched:
                @Shared(.alertsAreOn) var alertsAreOn
                return .merge(listenForTaps(), alertsAreOn ? watchForBeacon() : .none)

            case .alertTapped:
                // 已經連線或正在連線時，這則通知已經過時。
                guard case .connect = state else { return .none }
                return .send(.connect(.lookFor(name: MachineBeacon.vm07.machineName)))

            case .beaconEvent(.arrived):
                return .run { send in
                    // 使用者正在用 app，就不需要通知。
                    guard await !notificationClient.isAppActive() else { return }
                    await send(.arrivedWhileAway)
                }

            case .beaconEvent(.left):
                return .none

            case .arrivedWhileAway:
                @Shared(.alertsAreOn) var alertsAreOn
                @Shared(.alertRepeatLimit) var repeatLimit
                @Shared(.alertsQuietSince) var quietSince
                guard
                    alertsAreOn,
                    NearbyAlertPolicy.allowsAlert(
                        at: date.now, quietSince: quietSince, limit: repeatLimit
                    )
                else { return .none }
                restartQuietPeriod()
                return .run { _ in await notificationClient.post(.machineNearby) }

            case .enteredBackground:
                if case let .connect(connect) = state, connect.connectingID == nil {
                    // 若繼續尋找，之後可能在背景連上，卻沒有東西會再釋放它。
                    return connect.target == nil ? .none : .send(.connect(.stopLooking))
                }
                return .run { send in
                    await backgroundTime.hold {
                        try? await clock.sleep(for: Self.backgroundLimit)
                        while !Task.isCancelled {
                            await send(.releaseCheck)
                            try? await clock.sleep(for: Self.releaseCheckInterval)
                        }
                    }
                }
                .cancellable(id: CancelID.releaseChecks, cancelInFlight: true)

            case .becameActive:
                var checkPermissions = Effect<Action>.none
                if case let .connect(connect) = state, connect.alertSettings != nil {
                    // 使用者可能剛在「設定」app 裡改了權限。
                    checkPermissions = .send(.connect(.alertSettings(.presented(.checkPermissions))))
                }
                return .merge(.cancel(id: CancelID.releaseChecks), checkPermissions)

            case .releaseCheck:
                switch state {
                case let .connect(connect):
                    // 連線嘗試一定會結束，結束後要嘛有販賣機要釋放，要嘛沒有。
                    return connect.connectingID == nil ? .cancel(id: CancelID.releaseChecks) : .none
                case let .shop(shop) where shop.isPurchaseInProgress:
                    return .none
                case let .shop(shop):
                    // 使用者可能沒看到購買結果，而這個畫面即將消失，所以把結果帶到連線畫面。
                    return release(
                        &state,
                        notice: .releasedInBackground(purchaseMessage: shop.purchaseMessage)
                    )
                case .login:
                    return release(&state, notice: .releasedInBackground(purchaseMessage: nil))
                }

            case .connect, .login, .shop, .machineEvent:
                return .none
            }
        }
        .ifCaseLet(\.connect, action: \.connect) { ConnectFeature() }
        .ifCaseLet(\.login, action: \.login) { LoginFeature() }
        .ifCaseLet(\.shop, action: \.shop) { ShopFeature() }
    }
}

extension AppFeature {
    /// 持續接收使用者點擊走近通知的事件。
    private func listenForTaps() -> Effect<Action> {
        .run { send in
            for await _ in notificationClient.taps() {
                await send(.alertTapped)
            }
        }
    }

    /// 開始偵測販賣機的 iBeacon，把進入、離開範圍的事件送回 reducer。
    private func watchForBeacon() -> Effect<Action> {
        .run { send in
            for await event in beaconClient.events() {
                await send(.beaconEvent(event))
            }
        }
        .cancellable(id: CancelID.beacon, cancelInFlight: true)
    }

    /// 停止偵測 iBeacon。
    private func stopWatchingForBeacon() -> Effect<Action> {
        .concatenate(
            .cancel(id: CancelID.beacon),
            // 如果使用者在這期間又打開通知，這個停止動作會被取消。
            .run { _ in await beaconClient.stop() }
                .cancellable(id: CancelID.beacon)
        )
    }

    /// 重新開始「暫不通知」的計時。
    ///
    /// 連線期間販賣機的 iBeacon 會停止廣播，斷線後看起來像是又走近一次，所以連線開始和結束時都要重新計時。
    private func restartQuietPeriod() {
        @Shared(.alertsQuietSince) var quietSince
        $quietSince.withLock { $0 = date.now }
    }

    /// 中斷連線，讓其他手機能找到這台販賣機，並回到連線畫面。
    private func release(_ state: inout State, notice: ConnectFeature.Notice? = nil) -> Effect<Action> {
        state = .connect(ConnectFeature.State(notice: notice))
        restartQuietPeriod()
        // 先停止接收事件，這樣自己斷線才不會被當成連線中斷。
        return .merge(
            .cancel(id: CancelID.events),
            .cancel(id: LoginFeature.CancelID.idleTimer),
            .cancel(id: ShopFeature.CancelID.balanceChecks),
            .run { _ in
                await machineClient.disconnect()
                // 背景檢查佔用著背景執行時間，所以要等連線關閉後才結束它。
                Task.cancel(id: CancelID.releaseChecks)
            }
        )
    }
}
