import ComposableArchitecture
import Foundation
import Testing

@testable import Features

@MainActor
struct AlertSettingsTests {
    @Shared(.alertsAreOn) private var alertsAreOn
    @Shared(.alertRepeatLimit) private var repeatLimit

    @Test func turningAlertsOnAsksForNotifications() async {
        let requests = LockIsolated(0)
        let store = TestStore(initialState: AlertSettingsFeature.State()) {
            AlertSettingsFeature()
        } withDependencies: {
            $0.notificationClient.requestAuthorization = {
                requests.withValue { $0 += 1 }
                return true
            }
            $0.notificationClient.isAuthorized = { true }
            $0.beaconClient.authorization = { .always }
        }
        store.exhaustivity = .off

        await store.send(.alertsSwitched(on: true))
        await store.finish()

        #expect(alertsAreOn)
        #expect(requests.value == 1)
    }

    /// Asking for permission is not overridden, so it would fail the test.
    @Test func turningAlertsOffAsksForNothing() async {
        $alertsAreOn.withLock { $0 = true }
        let store = TestStore(initialState: AlertSettingsFeature.State()) {
            AlertSettingsFeature()
        }
        store.exhaustivity = .off

        await store.send(.alertsSwitched(on: false))
        await store.finish()

        #expect(!alertsAreOn)
    }

    @Test func repeatLimitIsStored() async {
        let store = TestStore(initialState: AlertSettingsFeature.State()) {
            AlertSettingsFeature()
        }
        store.exhaustivity = .off

        await store.send(.repeatLimitChosen(.oneMinute))
        #expect(repeatLimit == .oneMinute)

        await store.send(.repeatLimitChosen(.noLimit))
        #expect(repeatLimit == .noLimit)
    }

    /// Goes through all three features, because only `AppFeature` watches for the beacon.
    @Test func switchStartsAndStopsWatching() async {
        let (events, continuation) = AsyncStream.makeStream(of: BeaconEvent.self)
        let log = LockIsolated<[String]>([])
        continuation.onTermination = { _ in log.withValue { $0.append("ended") } }
        let store = TestStore(initialState: AppFeature.State()) {
            AppFeature()
        } withDependencies: {
            $0.beaconClient.events = {
                log.withValue { $0.append("watching") }
                return events
            }
            $0.beaconClient.stop = { log.withValue { $0.append("stopped") } }
            $0.notificationClient.requestAuthorization = { true }
            $0.notificationClient.isAuthorized = { true }
            $0.beaconClient.authorization = { .always }
        }
        store.exhaustivity = .off

        await store.send(\.connect.alertSettingsTapped)
        await store.send(\.connect.alertSettings.alertsSwitched, true)
        await eventually { !log.value.isEmpty }
        await settle()
        #expect(log.value == ["watching"])

        await store.send(\.connect.alertSettings.alertsSwitched, false)
        await store.finish()
        #expect(Set(log.value) == ["watching", "ended", "stopped"])
    }

    @Test func tapOnAnAlertClosesTheSettings() async {
        let store = TestStore(
            initialState: .connect(ConnectFeature.State(alertSettings: AlertSettingsFeature.State()))
        ) {
            AppFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
        }
        store.exhaustivity = .off

        await store.send(.alertTapped)
        await store.receive(\.connect.lookFor)

        #expect(store.state == .connect(ConnectFeature.State(target: "VM-07")))
        await store.skipInFlightEffects()
    }

    // MARK: Missing permissions

    private nonisolated static let notificationsNeeded =
        "Allow notifications in Settings to get alerts."
    private nonisolated static let locationNeeded =
        "Set location access to \u{201C}Always\u{201D} in Settings to get alerts."

    private func makeStore(
        notifications: Bool, location: LocationAccess
    ) -> TestStoreOf<AlertSettingsFeature> {
        let store = TestStore(initialState: AlertSettingsFeature.State()) {
            AlertSettingsFeature()
        } withDependencies: {
            $0.notificationClient.isAuthorized = { notifications }
            $0.notificationClient.requestAuthorization = { notifications }
            $0.beaconClient.authorization = { location }
        }
        store.exhaustivity = .off
        return store
    }

    @Test(arguments: [
        (false, LocationAccess.always, notificationsNeeded),
        (false, .denied, notificationsNeeded),
        (true, .whenInUse, locationNeeded),
        (true, .denied, locationNeeded),
        (true, .always, nil),
        // iOS is still asking.
        (true, .notDetermined, nil),
    ] as [(Bool, LocationAccess, String?)])
    func missingPermissionIsExplained(
        notifications: Bool, location: LocationAccess, message: String?
    ) async {
        let store = makeStore(notifications: notifications, location: location)
        store.state.$alertsAreOn.withLock { $0 = true }

        await store.send(.checkPermissions)
        await store.receive(\.permissionsRead)

        #expect(store.state.permissionMessage == message)
    }

    @Test func nothingIsExplainedWhileAlertsAreOff() async {
        let store = makeStore(notifications: false, location: .denied)

        await store.send(.checkPermissions)
        await store.receive(\.permissionsRead)

        #expect(store.state.permissionMessage == nil)
    }

    @Test func permissionsAreReadAfterTheUserAnswers() async {
        let store = makeStore(notifications: false, location: .always)

        await store.send(.alertsSwitched(on: true))
        await store.receive(\.permissionsRead)

        #expect(store.state.permissionMessage == Self.notificationsNeeded)
    }

    /// iOS shows two prompts, and the app becomes active between them.
    @Test func nothingIsExplainedUntilTheUserAnswers() async {
        let (answer, continuation) = AsyncStream.makeStream(of: Void.self)
        let store = makeStore(notifications: false, location: .whenInUse)
        store.dependencies.notificationClient.requestAuthorization = {
            for await _ in answer {}
            return false
        }
        // Opening the screen reads the permissions, before the user was ever asked.
        await store.send(.checkPermissions)
        await store.receive(\.permissionsRead)

        await store.send(.alertsSwitched(on: true))
        #expect(store.state.permissionMessage == nil)
        await store.send(.checkPermissions)
        await store.receive(\.permissionsRead)
        #expect(store.state.permissionMessage == nil)

        continuation.finish()
        await store.receive(\.permissionsRequested)
        await store.receive(\.permissionsRead)
        #expect(store.state.permissionMessage == Self.notificationsNeeded)
    }

    /// The user may return from the Settings app.
    @Test func permissionsAreReadWhenTheAppBecomesActive() async {
        $alertsAreOn.withLock { $0 = true }
        let store = TestStore(
            initialState: .connect(ConnectFeature.State(alertSettings: AlertSettingsFeature.State()))
        ) {
            AppFeature()
        } withDependencies: {
            $0.notificationClient.isAuthorized = { true }
            $0.beaconClient.authorization = { .whenInUse }
        }
        store.exhaustivity = .off

        await store.send(.becameActive)
        await store.receive(\.connect.alertSettings.permissionsRead)

        guard case let .connect(connect) = store.state else {
            Issue.record("Not on the connection screen")
            return
        }
        #expect(connect.alertSettings?.permissionMessage == Self.locationNeeded)
    }
}
