import ComposableArchitecture
import Foundation
import Testing

@testable import Features

/// Alerts about a nearby machine, which `AppFeature` decides on whichever screen is showing.
@MainActor
struct NearbyAlertTests {
    @Shared(.alertsAreOn) private var alertsAreOn
    @Shared(.alertRepeatLimit) private var repeatLimit
    @Shared(.alertsQuietSince) private var quietSince

    private let now = LockIsolated(Date(timeIntervalSince1970: 1_800_000_000))
    private let posted = LockIsolated<[NearbyAlert]>([])
    private let isAppActive = LockIsolated(false)
    private let beacon = AsyncStream.makeStream(of: BeaconEvent.self)

    /// Connecting is not overridden, so a connection would fail the test.
    private func makeStore(
        _ state: AppFeature.State = AppFeature.State()
    ) -> TestStoreOf<AppFeature> {
        let store = TestStore(initialState: state) {
            AppFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.date = DateGenerator { [now] in now.value }
            $0.beaconClient.events = { [beacon] in beacon.stream }
            $0.notificationClient.taps = { .finished }
            $0.notificationClient.isAppActive = { [isAppActive] in isAppActive.value }
            $0.notificationClient.post = { [posted] alert in posted.withValue { $0.append(alert) } }
        }
        // These tests are about what is posted. The steps in between are not part of the behavior.
        store.exhaustivity = .off
        return store
    }

    private func arrive(_ store: TestStoreOf<AppFeature>) async {
        await store.send(.beaconEvent(.arrived))
        await store.finish()
    }

    @Test func userArrives() async {
        $alertsAreOn.withLock { $0 = true }
        let store = makeStore()
        await store.send(.appLaunched)

        beacon.continuation.yield(.arrived)

        await eventually { !posted.value.isEmpty }
        await settle()
        #expect(
            posted.value == [
                NearbyAlert(title: "Vending machine nearby", body: "Tap to connect and buy.")
            ]
        )
        #expect(store.state == AppFeature.State())
        beacon.continuation.finish()
        await store.finish()
    }

    @Test func appIsAlreadyOpen() async {
        $alertsAreOn.withLock { $0 = true }
        isAppActive.setValue(true)
        let store = makeStore()
        await arrive(store)
        #expect(posted.value.isEmpty)

        isAppActive.setValue(false)
        now.withValue { $0 += 60 }
        await arrive(store)
        #expect(posted.value.count == 1)
    }

    @Test func userLeaves() async {
        $alertsAreOn.withLock { $0 = true }
        let store = makeStore()
        await store.send(.beaconEvent(.left))
        await store.finish()
        #expect(posted.value.isEmpty)
    }

    /// iOS was seen to do this, and the limit being off must not turn it into two alerts.
    @Test func oneArrivalIsReportedTwice() async {
        $alertsAreOn.withLock { $0 = true }
        $repeatLimit.withLock { $0 = .noLimit }
        let store = makeStore()
        await store.send(.beaconEvent(.arrived))
        await store.send(.beaconEvent(.arrived))
        await store.finish()
        #expect(posted.value.count == 1)
    }

    @Test func appWasRestarted() async {
        $alertsAreOn.withLock { $0 = true }
        await arrive(makeStore())
        #expect(posted.value.count == 1)

        now.withValue { $0 += 10 * 60 }
        await arrive(makeStore())
        #expect(posted.value.count == 1)
    }

    @Test func alertsAreTurnedOff() async {
        $alertsAreOn.withLock { $0 = true }
        let store = makeStore()
        await store.send(.appLaunched)
        $alertsAreOn.withLock { $0 = false }

        beacon.continuation.yield(.arrived)
        beacon.continuation.finish()

        await store.finish()
        #expect(posted.value.isEmpty)
    }

    /// Also covers iOS starting the app: nothing but `appLaunched` is sent.
    @Test func appIsStartedAgain() async {
        $alertsAreOn.withLock { $0 = true }
        let isWatching = LockIsolated(false)
        let store = makeStore()
        store.dependencies.beaconClient.events = {
            isWatching.setValue(true)
            return .finished
        }
        await store.send(.appLaunched)
        await store.finish()
        #expect(isWatching.value)
    }

    /// Nothing else is overridden, so watching for the beacon or asking for permission fails the test.
    @Test func firstStart() async {
        #expect(!alertsAreOn)
        #expect(repeatLimit == .thirtyMinutes)
        let store = TestStore(initialState: AppFeature.State()) {
            AppFeature()
        } withDependencies: {
            $0.notificationClient.taps = { .finished }
        }
        await store.send(.appLaunched)
        await store.finish()
    }

    private static let shop = AppFeature.State.shop(ShopFeature.State(name: "ALICE", balance: 50))

    /// The machine stops its beacon during a connection, so it seems to arrive again afterwards.
    @Test func beaconReturnsAfterAPurchase() async {
        $alertsAreOn.withLock { $0 = true }
        let store = makeStore(Self.shop)
        store.dependencies.machineClient.logout = {}
        store.dependencies.machineClient.disconnect = {}
        await store.send(\.shop.logoutTapped)
        await store.receive(\.shop.delegate.loggedOut)
        #expect(store.state == AppFeature.State())

        now.withValue { $0 += 60 }
        await arrive(store)
        #expect(posted.value.isEmpty)

        now.withValue { $0 += 29 * 60 }
        await arrive(store)
        #expect(posted.value.count == 1)
    }

    @Test func beaconReturnsAfterALostConnection() async {
        $alertsAreOn.withLock { $0 = true }
        let store = makeStore(Self.shop)
        await store.send(.machineEvent(.disconnected))

        now.withValue { $0 += 60 }
        await arrive(store)
        #expect(posted.value.isEmpty)
    }

    /// Nobody can record the end of the connection, so its start counts as well.
    @Test func appIsClosedWhileConnected() async {
        $alertsAreOn.withLock { $0 = true }
        let store = makeStore()
        store.dependencies.machineClient.events = { .finished }
        await store.send(\.connect.delegate.connected)
        await store.finish()

        now.withValue { $0 += 6 * 60 }
        await arrive(makeStore())
        #expect(posted.value.isEmpty)
    }
}
