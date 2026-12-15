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
}
