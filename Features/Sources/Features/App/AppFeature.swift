import ComposableArchitecture

/// Shows one screen at a time, matching the machine's own state: not connected or connected.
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
        /// Sent once, as soon as the app runs. iOS may start it in the background, without a screen.
        case appLaunched
        case beaconEvent(BeaconEvent)
        case alertTapped
        /// The user arrived at the machine while the app was not on screen.
        case arrivedWhileAway
        case enteredBackground
        case becameActive
        /// Releases the machine, if the app is still in the background and nothing needs it.
        case releaseCheck
    }

    static let machineLoggedOutMessage = "The machine logged you out. Log in again."

    private enum CancelID { case events, releaseChecks, beacon }

    /// How long the app keeps the connection after the user leaves.
    private static let backgroundLimit = Duration.seconds(5)

    /// How often to check again when the connection could not be released yet.
    private static let releaseCheckInterval = Duration.seconds(1)

    @Dependency(\.backgroundTime) private var backgroundTime
    @Dependency(\.beaconClient) private var beaconClient
    @Dependency(\.continuousClock) private var clock
    @Dependency(\.date) private var date
    @Dependency(\.machineClient) private var machineClient
    @Dependency(\.notificationClient) private var notificationClient

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .connect(.delegate(.connected)):
                // Also now, because an app that is closed while connected cannot record the end.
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
                // A purchase still waiting for its reply may or may not have been paid for.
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
                // With a connection, or while one is being made, the alert is out of date.
                guard case .connect = state else { return .none }
                return .send(.connect(.lookFor(name: MachineBeacon.vm07.machineName)))

            case .beaconEvent(.arrived):
                return .run { send in
                    // Someone who is already using the app needs no alert.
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
                    // A search that went on could connect later, with nothing to release it.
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
                    // The user may have changed them in the Settings app.
                    checkPermissions = .send(.connect(.alertSettings(.presented(.checkPermissions))))
                }
                return .merge(.cancel(id: CancelID.releaseChecks), checkPermissions)

            case .releaseCheck:
                switch state {
                case let .connect(connect):
                    // An attempt always ends, and then there is either a machine to release or not.
                    return connect.connectingID == nil ? .cancel(id: CancelID.releaseChecks) : .none
                case let .shop(shop) where shop.isPurchaseInProgress:
                    return .none
                case let .shop(shop):
                    // The user may not have seen how the purchase ended, and this screen goes away.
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
    private func listenForTaps() -> Effect<Action> {
        .run { send in
            for await _ in notificationClient.taps() {
                await send(.alertTapped)
            }
        }
    }

    private func watchForBeacon() -> Effect<Action> {
        .run { send in
            for await event in beaconClient.events() {
                await send(.beaconEvent(event))
            }
        }
        .cancellable(id: CancelID.beacon, cancelInFlight: true)
    }

    private func stopWatchingForBeacon() -> Effect<Action> {
        .concatenate(
            .cancel(id: CancelID.beacon),
            // Cancelled if the user turns the alerts on again in the meantime.
            .run { _ in await beaconClient.stop() }
                .cancellable(id: CancelID.beacon)
        )
    }

    /// The machine's beacon is off during a connection, so it seems to arrive again afterwards.
    private func restartQuietPeriod() {
        @Shared(.alertsQuietSince) var quietSince
        $quietSince.withLock { $0 = date.now }
    }

    /// Closes the connection so that other phones can find the machine, and returns to the
    /// connection screen.
    private func release(_ state: inout State, notice: ConnectFeature.Notice? = nil) -> Effect<Action> {
        state = .connect(ConnectFeature.State(notice: notice))
        restartQuietPeriod()
        // Stop listening first, so that closing the link is not reported as a loss.
        return .merge(
            .cancel(id: CancelID.events),
            .cancel(id: LoginFeature.CancelID.idleTimer),
            .cancel(id: ShopFeature.CancelID.balanceChecks),
            .run { _ in
                await machineClient.disconnect()
                // The checks hold the background time, so they end only once the link is closed.
                Task.cancel(id: CancelID.releaseChecks)
            }
        )
    }
}
