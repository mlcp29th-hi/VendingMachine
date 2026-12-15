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
}
