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
}
