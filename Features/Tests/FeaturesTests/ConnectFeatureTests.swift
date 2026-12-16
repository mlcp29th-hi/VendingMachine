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

    @Test func connectionFails() async {
        let store = makeStore()
        store.dependencies.continuousClock = TestClock()
        store.dependencies.machineClient.connect = { _ in throw MachineError.connectionFailed }

        await store.send(.machineTapped(hmSoft.id)) { $0.connectingID = hmSoft.id }
        await store.receive(\.connectionFailed) {
            $0.connectingID = nil
            $0.notice = .connectionFailed
        }
        #expect(store.state.notice?.message == "Could not connect. Try again.")

        // The user can select a machine again, which clears the message.
        await store.send(.machineTapped(team7.id)) {
            $0.connectingID = team7.id
            $0.notice = nil
        }
        await store.receive(\.connectionFailed) {
            $0.connectingID = nil
            $0.notice = .connectionFailed
        }
    }

    @Test func connectionTakesTooLong() async {
        let clock = TestClock()
        let cancelled = LockIsolated(false)
        let store = makeStore()
        store.dependencies.continuousClock = clock
        store.dependencies.machineClient.connect = { _ in
            await withTaskCancellationHandler {
                try? await Task.never()
            } onCancel: {
                cancelled.setValue(true)
            }
        }

        await store.send(.machineTapped(hmSoft.id)) { $0.connectingID = hmSoft.id }
        await clock.advance(by: .milliseconds(9999))
        #expect(store.state.connectingID == hmSoft.id)
        await clock.advance(by: .milliseconds(1))
        await store.receive(\.connectionFailed) {
            $0.connectingID = nil
            $0.notice = .connectionFailed
        }
        await store.finish()
        #expect(cancelled.value)
    }

    @Test func secondSelectionWhileConnecting() async {
        let attempts = LockIsolated<[DiscoveredMachine.ID]>([])
        let store = makeStore()
        store.dependencies.continuousClock = TestClock()
        store.dependencies.machineClient.connect = { id in
            attempts.withValue { $0.append(id) }
            try await Task.never()
        }

        let connecting = await store.send(.machineTapped(hmSoft.id)) { $0.connectingID = hmSoft.id }
        await store.send(.machineTapped(team7.id))
        await eventually { !attempts.value.isEmpty }
        #expect(attempts.value == [hmSoft.id])
        await connecting.cancel()
    }

    @Test(arguments: [[], [DiscoveredMachine(id: UUID(0), name: "HMSoft")]])
    func searchingHintsThatAMachineMayBeInUse(machines: [DiscoveredMachine]) {
        #expect(
            ConnectFeature.State(machines: machines).searchHint
                == "Don't see your machine? Someone else may be using it."
        )
    }

    @Test(arguments: [BluetoothProblem.poweredOff, .unauthorized, .unsupported])
    func hintIsNotShownWithoutBluetooth(problem: BluetoothProblem) {
        #expect(ConnectFeature.State(problem: problem).searchHint == nil)
    }

    // MARK: Looking for the machine from the alert

    private let vm07 = DiscoveredMachine(id: UUID(7), name: "VM-07")

    /// Connecting is not overridden, so a connection would fail the test.
    @Test func targetIsNotFound() async {
        let clock = TestClock()
        let store = makeStore()
        store.dependencies.continuousClock = clock

        await store.send(.lookFor(name: "VM-07")) { $0.target = "VM-07" }
        await store.send(.scanUpdated(.machines([hmSoft]))) { $0.machines = [hmSoft] }
        await clock.advance(by: .milliseconds(9999))
        #expect(store.state.target == "VM-07")
        await clock.advance(by: .milliseconds(1))
        await store.receive(\.targetNotFound) {
            $0.target = nil
            $0.notice = .machineNotFound(name: "VM-07")
        }
        #expect(
            store.state.notice?.message
                == "VM-07 was not found. Someone else may be using it."
        )

        await store.send(.scanUpdated(.machines([hmSoft, vm07]))) { $0.machines = [hmSoft, vm07] }
    }

    /// The exhaustive store also proves that the 10-second limit ended with the search.
    @Test func userChoosesAnotherMachine() async {
        let attempts = LockIsolated<[DiscoveredMachine.ID]>([])
        let store = makeStore()
        store.dependencies.continuousClock = TestClock()
        let (gate, connected) = AsyncStream.makeStream(of: Void.self)
        store.dependencies.machineClient.connect = { id in
            attempts.withValue { $0.append(id) }
            for await _ in gate {}
        }

        await store.send(.lookFor(name: "VM-07")) { $0.target = "VM-07" }
        await store.send(.machineTapped(hmSoft.id)) {
            $0.target = nil
            $0.connectingID = hmSoft.id
        }
        await store.send(.scanUpdated(.machines([hmSoft, vm07]))) { $0.machines = [hmSoft, vm07] }
        connected.finish()
        await store.receive(\.connected)
        await store.receive(\.delegate.connected)
        #expect(attempts.value == [hmSoft.id])
    }

    @Test func bluetoothIsOffWhileLooking() async {
        let store = makeStore()
        store.dependencies.continuousClock = TestClock()

        await store.send(.lookFor(name: "VM-07")) { $0.target = "VM-07" }
        await store.send(.scanUpdated(.unavailable(.poweredOff))) {
            $0.problem = .poweredOff
            $0.target = nil
        }
        #expect(store.state.problemMessage == "Turn on Bluetooth to find vending machines.")
        await store.send(.scanUpdated(.machines([vm07]))) {
            $0.machines = [vm07]
            $0.problem = nil
        }
    }

    @Test func bluetoothIsAlreadyKnownToBeOff() async {
        let store = TestStore(initialState: ConnectFeature.State(problem: .poweredOff)) {
            ConnectFeature()
        }
        await store.send(.lookFor(name: "VM-07"))
        await store.send(.scanUpdated(.machines([vm07]))) {
            $0.machines = [vm07]
            $0.problem = nil
        }
    }
}
