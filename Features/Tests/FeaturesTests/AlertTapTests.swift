import ComposableArchitecture
import Foundation
import Testing

@testable import Features

/// What happens after the user taps the alert about a nearby machine.
@MainActor
struct AlertTapTests {
    private let hmSoft = DiscoveredMachine(id: UUID(0), name: "HMSoft")
    private let vm07 = DiscoveredMachine(id: UUID(7), name: "VM-07")
    private let clock = TestClock()
    private let connections = LockIsolated<[DiscoveredMachine.ID]>([])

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

    /// Starts from the tap that iOS delivers, also when that tap started the app.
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

    /// The app was open before, and the machine is still in its list.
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

    /// Nothing would release a connection that completes in the background after the search.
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
