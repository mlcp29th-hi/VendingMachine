// 走近通知的測試：何時通知、何時不通知、重複間隔，以及 app 重新啟動後的行為。

import ComposableArchitecture
import Foundation
import Testing

@testable import Features

/// 走近通知；不論顯示哪個畫面，都由 `AppFeature` 決定要不要通知。
@MainActor
struct NearbyAlertTests {
    @Shared(.alertsAreOn) private var alertsAreOn
    @Shared(.alertRepeatLimit) private var repeatLimit
    @Shared(.alertsQuietSince) private var quietSince

    private let now = LockIsolated(Date(timeIntervalSince1970: 1_800_000_000))
    private let posted = LockIsolated<[NearbyAlert]>([])
    private let isAppActive = LockIsolated(false)
    private let beacon = AsyncStream.makeStream(of: BeaconEvent.self)

    /// 沒有替換連線的函式，所以只要連線，測試就會失敗。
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
        // 這些測試只關心有沒有發出通知，中間的步驟不是要測的行為。
        store.exhaustivity = .off
        return store
    }

    /// 模擬使用者在 app 不在畫面上時走到販賣機旁。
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

    /// 實際觀察過 iOS 這樣做；即使不限制間隔，也不能因此通知兩次。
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

    /// 也涵蓋 iOS 在背景啟動 app 的情況：除了 `appLaunched` 不送其他動作。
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

    /// 其他函式都沒替換，所以只要偵測 iBeacon 或詢問權限，測試就會失敗。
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

    /// 連線期間販賣機的 iBeacon 會停止，斷線後看起來像又走近一次。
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

    /// 沒有人能記錄連線結束的時間，所以連線開始的時間也算數。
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
