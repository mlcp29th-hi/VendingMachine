import ComposableArchitecture
import Foundation
import Testing

@testable import Features

@MainActor
struct ConnectFeatureTests {
    private let hmSoft = DiscoveredMachine(id: UUID(0), name: "HMSoft")
    private let team7 = DiscoveredMachine(id: UUID(1), name: "Team7")

    /// A store whose search reports the given updates and then ends.
    private func makeStore(
        scan updates: ScanUpdate...
    ) -> TestStoreOf<ConnectFeature> {
        TestStore(initialState: ConnectFeature.State()) {
            ConnectFeature()
        } withDependencies: {
            $0.machineClient.scan = {
                AsyncStream { continuation in
                    updates.forEach { continuation.yield($0) }
                    continuation.finish()
                }
            }
        }
    }

    @Test func twoMachinesAreNearby() async {
        let store = makeStore(scan: .machines([hmSoft]), .machines([hmSoft, team7]))

        await store.send(.task)
        await store.receive(\.scanUpdated) { $0.machines = [hmSoft] }
        await store.receive(\.scanUpdated) { $0.machines = [hmSoft, team7] }

        #expect(store.state.machines.map(\.displayName) == ["HMSoft", "Team7"])
    }

    @Test(arguments: [nil, ""])
    func machineHasNoName(name: String?) async {
        let unnamed = DiscoveredMachine(id: UUID(2), name: name)
        let store = makeStore(scan: .machines([unnamed]))

        await store.send(.task)
        await store.receive(\.scanUpdated) { $0.machines = [unnamed] }

        #expect(store.state.machines.map(\.displayName) == ["Unnamed machine"])
    }

    @Test func bluetoothIsOff() async {
        let store = makeStore(scan: .unavailable(.poweredOff))
        await store.send(.task)
        await store.receive(\.scanUpdated) { $0.problem = .poweredOff }
        #expect(store.state.problemMessage == "Turn on Bluetooth to find vending machines.")
    }

    @Test func permissionIsDenied() async {
        let store = makeStore(scan: .unavailable(.unauthorized))
        await store.send(.task)
        await store.receive(\.scanUpdated) { $0.problem = .unauthorized }
        #expect(
            store.state.problemMessage
                == "Allow Bluetooth access in Settings to find vending machines."
        )
    }

    @Test func deviceHasNoBluetooth() async {
        let store = makeStore(scan: .unavailable(.unsupported))
        await store.send(.task)
        await store.receive(\.scanUpdated) { $0.problem = .unsupported }
        #expect(store.state.problemMessage == "This device does not support Bluetooth.")
    }

    @Test func bluetoothIsTurnedOnAfterwards() async {
        let store = makeStore(scan: .unavailable(.poweredOff), .machines([hmSoft]))
        await store.send(.task)
        await store.receive(\.scanUpdated) { $0.problem = .poweredOff }
        await store.receive(\.scanUpdated) {
            $0.problem = nil
            $0.machines = [hmSoft]
        }
        #expect(store.state.problemMessage == nil)
    }

    @Test func bluetoothIsTurnedOffWhileSearching() async {
        let store = makeStore(scan: .machines([hmSoft]), .unavailable(.poweredOff))
        await store.send(.task)
        await store.receive(\.scanUpdated) { $0.machines = [hmSoft] }
        await store.receive(\.scanUpdated) {
            $0.machines = []
            $0.problem = .poweredOff
        }
    }
}
