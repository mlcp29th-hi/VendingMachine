// 點擊走近通知後的測試：自動尋找並連線、找不到時的說明、各種時機下的點擊。

import ComposableArchitecture
import Foundation
import Testing

@testable import Features

/// 使用者點了走近通知之後的行為。
@MainActor
struct AlertTapTests {
    private let hmSoft = DiscoveredMachine(id: UUID(0), name: "HMSoft")
    private let vm07 = DiscoveredMachine(id: UUID(7), name: "VM-07")
    private let clock = TestClock()
    private let connections = LockIsolated<[DiscoveredMachine.ID]>([])

    /// 從指定的畫面開始，記錄 app 連到哪台販賣機。
    private func makeStore(_ state: AppFeature.State) -> TestStoreOf<AppFeature> {
        let store = TestStore(initialState: state) {
            AppFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.date.now = Date(timeIntervalSince1970: 0)
            $0.machineClient.connect = { [connections] id in connections.withValue { $0.append(id) } }
            $0.machineClient.events = { .finished }
        }
        store.exhaustivity = .off
        return store
    }

    /// 從 iOS 傳來的點擊開始測，也涵蓋這次點擊啟動 app 的情況。
    @Test func machineIsFound() async {
        let store = makeStore(AppFeature.State())
        let (taps, continuation) = AsyncStream.makeStream(of: Void.self)
        store.dependencies.notificationClient.taps = { taps }
        continuation.yield()
        continuation.finish()
        await store.send(.appLaunched)
        await store.receive(\.alertTapped)

        await store.send(\.connect.scanUpdated, .machines([hmSoft]))
        await settle()
        #expect(connections.value.isEmpty)

        await store.send(\.connect.scanUpdated, .machines([hmSoft, vm07]))
        await store.receive(\.connect.delegate.connected)
        #expect(connections.value == [vm07.id])
        #expect(store.state == .login(LoginFeature.State()))
    }

    /// app 之前就開著，販賣機已經在清單上。
    @Test func machineIsAlreadyListed() async {
        let store = makeStore(.connect(ConnectFeature.State(machines: [hmSoft, vm07])))
        await store.send(.alertTapped)
        await store.receive(\.connect.delegate.connected)
        #expect(connections.value == [vm07.id])
    }

    @Test func connectionIsBeingMade() async {
        let state = AppFeature.State.connect(
            ConnectFeature.State(machines: [hmSoft, vm07], connectingID: hmSoft.id)
        )
        let store = makeStore(state)
        await store.send(.alertTapped)
        await store.send(\.connect.scanUpdated, .machines([hmSoft, vm07]))
        await store.finish()
        #expect(connections.value.isEmpty)
        #expect(store.state == state)
    }

    @Test(arguments: [
        AppFeature.State.login(LoginFeature.State(name: "ALI")),
        .shop(ShopFeature.State(name: "ALICE", balance: 50)),
    ])
    func alreadyConnected(state: AppFeature.State) async {
        let store = makeStore(state)
        await store.send(.alertTapped)
        await store.finish()
        #expect(connections.value.isEmpty)
        #expect(store.state == state)
    }

    /// 搜尋後才在背景完成的連線，沒有東西會釋放它，所以不能連線。
    @Test func userLeavesWhileSearching() async {
        let store = makeStore(AppFeature.State())
        await store.send(.alertTapped)
        await store.receive(\.connect.lookFor)

        await store.send(.enteredBackground)
        await store.receive(\.connect.stopLooking)
        await store.send(\.connect.scanUpdated, .machines([vm07]))
        await settle()
        #expect(connections.value.isEmpty)

        await store.send(.becameActive)
        await store.send(\.connect.scanUpdated, .machines([hmSoft, vm07]))
        await clock.advance(by: .seconds(10))
        await store.finish()
        #expect(connections.value.isEmpty)
        #expect(store.state == .connect(ConnectFeature.State(machines: [hmSoft, vm07])))
    }
}
