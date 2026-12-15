import ComposableArchitecture
import Foundation
import Testing

@testable import Features

@MainActor
struct AppFeatureTests {
    @Test func wiring() {
        let store = TestStore(initialState: AppFeature.State()) {
            AppFeature()
        }
        #expect(store.state == AppFeature.State())
    }

    @Test func connectionSucceeds() async {
        let machine = DiscoveredMachine(id: UUID(0), name: "HMSoft")
        let store = TestStore(
            initialState: .connect(ConnectFeature.State(machines: [machine]))
        ) {
            AppFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.machineClient.connect = { #expect($0 == machine.id) }
        }

        await store.send(\.connect.machineTapped, machine.id) {
            $0.modify(\.connect) { $0.connectingID = machine.id }
        }
        await store.receive(\.connect.connected)
        await store.receive(\.connect.delegate.connected) { $0 = .login(LoginFeature.State()) }
    }
}
