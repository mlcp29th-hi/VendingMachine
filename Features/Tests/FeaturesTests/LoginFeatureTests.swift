import ComposableArchitecture
import Testing

@testable import Features

@MainActor
struct LoginFeatureTests {
    @Test(arguments: ["ALICE123", "alice", "A", "12345678"])
    func validCredentials(name: String) {
        #expect(LoginFeature.State(name: name, pin: "0420").canSubmit)
    }

    @Test(arguments: ["", "ALICE1234", "AL ICE", "A,B", "小明", "ÀLICE"])
    func invalidNames(name: String) {
        #expect(!LoginFeature.State(name: name, pin: "1234").canSubmit)
    }

    @Test(arguments: ["", "123", "12345", "12a4", "１２３４", "12 4", "-123"])
    func invalidPINs(pin: String) {
        #expect(!LoginFeature.State(name: "ALICE", pin: pin).canSubmit)
    }

    @Test func wrongNameOrPIN() async {
        let store = TestStore(initialState: LoginFeature.State(name: "alice", pin: "1234")) {
            LoginFeature()
        } withDependencies: {
            $0.machineClient.login = { _, _ in throw MachineError.refused }
        }

        await store.send(.loginTapped) { $0.isWorking = true }
        await store.receive(\.failed) {
            $0.isWorking = false
            $0.message = "Wrong name or PIN."
        }
        #expect(store.state.canSubmit)
    }

    @Test(arguments: [
        (MachineError.nameTaken, "That name is already in use."),
        (.full, "The machine cannot hold more accounts."),
    ])
    func registrationRefused(error: MachineError, message: String) async {
        let store = TestStore(initialState: LoginFeature.State(name: "alice", pin: "1234")) {
            LoginFeature()
        } withDependencies: {
            $0.machineClient.register = { _, _ in throw error }
        }

        await store.send(.registerTapped) { $0.isWorking = true }
        await store.receive(\.failed) {
            $0.isWorking = false
            $0.message = message
        }
    }

    @Test func repeatedTap() async {
        let requests = LockIsolated(0)
        let store = TestStore(initialState: LoginFeature.State(name: "alice", pin: "1234")) {
            LoginFeature()
        } withDependencies: {
            $0.machineClient.login = { _, _ in
                requests.withValue { $0 += 1 }
                try await Task.never()
                return 0
            }
        }

        let login = await store.send(.loginTapped) { $0.isWorking = true }
        #expect(!store.state.canSubmit)
        await store.send(.loginTapped)
        await store.send(.registerTapped)

        await eventually { requests.value >= 1 }
        await settle()
        #expect(requests.value == 1)
        await login.cancel()
    }
}
