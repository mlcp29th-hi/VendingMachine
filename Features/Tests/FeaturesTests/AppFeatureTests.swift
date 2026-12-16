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
            $0.machineClient.events = { .finished }
        }

        await store.send(\.connect.machineTapped, machine.id) {
            $0.modify(\.connect) { $0.connectingID = machine.id }
        }
        await store.receive(\.connect.connected)
        await store.receive(\.connect.delegate.connected) { $0 = .login(LoginFeature.State()) }
    }

    @Test func connectionDropsOnTheLoginScreen() async {
        let machine = DiscoveredMachine(id: UUID(0), name: "HMSoft")
        let (events, continuation) = AsyncStream.makeStream(of: MachineEvent.self)
        let store = TestStore(
            initialState: .connect(ConnectFeature.State(machines: [machine]))
        ) {
            AppFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.machineClient.connect = { _ in }
            $0.machineClient.events = { events }
        }
        await store.send(\.connect.machineTapped, machine.id) {
            $0.modify(\.connect) { $0.connectingID = machine.id }
        }
        await store.receive(\.connect.connected)
        await store.receive(\.connect.delegate.connected) { $0 = .login(LoginFeature.State()) }

        continuation.yield(.disconnected)

        await store.receive(\.machineEvent) {
            $0 = .connect(ConnectFeature.State(notice: .connectionLost))
        }
        #expect(
            ConnectFeature.Notice.connectionLost.message
                == "Connection to the machine was lost."
        )
        continuation.finish()
    }

    @Test func loginSucceeds() async {
        let store = TestStore(
            initialState: .login(LoginFeature.State(name: "alice", pin: "1234"))
        ) {
            AppFeature()
        } withDependencies: {
            $0.machineClient.login = { name, pin in
                #expect(name == "alice")
                #expect(pin == "1234")
                return 50
            }
        }

        await store.send(\.login.loginTapped) { $0.modify(\.login) { $0.isWorking = true } }
        await store.receive(\.login.loggedIn)
        await store.receive(\.login.delegate.authenticated) {
            $0 = .shop(ShopFeature.State(name: "ALICE", balance: 50))
        }
    }

    @Test func registrationSucceeds() async {
        let store = TestStore(
            initialState: .login(LoginFeature.State(name: "bob", pin: "5678"))
        ) {
            AppFeature()
        } withDependencies: {
            $0.machineClient.register = { name, pin in
                #expect(name == "bob")
                #expect(pin == "5678")
                return 0
            }
        }

        await store.send(\.login.registerTapped) { $0.modify(\.login) { $0.isWorking = true } }
        await store.receive(\.login.loggedIn)
        await store.receive(\.login.delegate.authenticated) {
            $0 = .shop(ShopFeature.State(name: "BOB", balance: 0))
        }
    }

    /// A refusal means that the machine had already logged the user out.
    @Test(arguments: [nil, MachineError.refused])
    func logout(error: MachineError?) async {
        let disconnects = LockIsolated(0)
        let store = TestStore(
            initialState: .shop(ShopFeature.State(name: "ALICE", balance: 50))
        ) {
            AppFeature()
        } withDependencies: {
            $0.machineClient.logout = { if let error { throw error } }
            $0.machineClient.disconnect = { disconnects.withValue { $0 += 1 } }
        }

        await store.send(\.shop.logoutTapped)
        await store.receive(\.shop.logoutFinished)
        await store.receive(\.shop.delegate.loggedOut) { $0 = .connect(ConnectFeature.State()) }
        await store.finish()
        #expect(disconnects.value == 1)
    }

    @Test func checksStopAfterLoggingOut() async {
        let clock = TestClock()
        let checks = LockIsolated(0)
        let disconnects = LockIsolated(0)
        let store = TestStore(
            initialState: .shop(ShopFeature.State(name: "ALICE", balance: 50))
        ) {
            AppFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.machineClient.logout = {}
            $0.machineClient.balance = {
                checks.withValue { $0 += 1 }
                return 50
            }
            $0.machineClient.disconnect = { disconnects.withValue { $0 += 1 } }
        }

        await store.send(\.shop.task)
        await clock.advance(by: .seconds(2))
        await store.receive(\.shop.balanceChecked)
        await store.send(\.shop.logoutTapped)
        await store.receive(\.shop.logoutFinished)
        await store.receive(\.shop.delegate.loggedOut) { $0 = .connect(ConnectFeature.State()) }

        let before = checks.value
        await clock.advance(by: .seconds(10))
        #expect(checks.value == before)
        #expect(disconnects.value == 1)
    }

    @Test func idleUserIsLoggedOut() async {
        let clock = TestClock()
        let store = TestStore(
            initialState: .shop(ShopFeature.State(name: "ALICE", balance: 50))
        ) {
            AppFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.machineClient.balance = { throw MachineError.refused }
        }

        await store.send(\.shop.task)
        await clock.advance(by: .seconds(2))
        await store.receive(\.shop.balanceCheckFailed)
        await store.receive(\.shop.delegate.machineLoggedOut) {
            $0 = .login(LoginFeature.State(message: "The machine logged you out. Log in again."))
        }
    }

    @Test func refundEventReachesTheShop() async {
        let store = TestStore(
            initialState: .shop(
                ShopFeature.State(name: "ALICE", balance: 40, purchase: .dispensing(1))
            )
        ) {
            AppFeature()
        }

        await store.send(.machineEvent(.refunded(balance: 50)))
        await store.receive(\.shop.refunded) {
            $0.modify(\.shop) {
                $0.balance = 50
                $0.purchase = .refunded(1)
            }
        }
    }

    @Test func purchaseRefusedBecauseTheUserWasLoggedOut() async {
        let store = TestStore(
            initialState: .shop(ShopFeature.State(name: "ALICE", balance: 50))
        ) {
            AppFeature()
        } withDependencies: {
            $0.machineClient.buy = { _ in throw MachineError.refused }
            $0.machineClient.balance = { throw MachineError.refused }
        }

        await store.send(\.shop.itemTapped, 1) { $0.modify(\.shop) { $0.purchase = .buying(1) } }
        await store.receive(\.shop.purchaseFailed) { $0.modify(\.shop) { $0.purchase = nil } }
        await store.receive(\.shop.balanceCheckFailed)
        await store.receive(\.shop.delegate.machineLoggedOut) {
            $0 = .login(LoginFeature.State(message: "The machine logged you out. Log in again."))
        }
    }

    @Test func connectionDropsWhileLoggedIn() async {
        let store = TestStore(
            initialState: .shop(ShopFeature.State(name: "ALICE", balance: 50))
        ) {
            AppFeature()
        }

        await store.send(.machineEvent(.disconnected)) {
            $0 = .connect(ConnectFeature.State(notice: .connectionLost))
        }
    }

    @Test func connectionLostDuringAPurchase() async {
        let requests = LockIsolated(0)
        let (gate, _) = AsyncStream.makeStream(of: Void.self)
        let store = TestStore(
            initialState: .shop(ShopFeature.State(name: "ALICE", balance: 50))
        ) {
            AppFeature()
        } withDependencies: {
            $0.machineClient.buy = { _ in
                requests.withValue { $0 += 1 }
                for await _ in gate {}
                throw MachineError.disconnected
            }
        }
        await store.send(\.shop.itemTapped, 1) { $0.modify(\.shop) { $0.purchase = .buying(1) } }
        await eventually { requests.value == 1 }

        await store.send(.machineEvent(.disconnected)) {
            $0 = .connect(ConnectFeature.State(notice: .connectionLostDuringPurchase))
        }

        await settle()
        #expect(requests.value == 1)
        #expect(
            ConnectFeature.Notice.connectionLostDuringPurchase.message
                == "Connection lost during a purchase. It may have gone through. "
                + "Log in again and check your balance."
        )
    }

    @Test func wrongMachineChosen() async {
        let disconnected = LockIsolated(false)
        let store = TestStore(initialState: .login(LoginFeature.State())) {
            AppFeature()
        } withDependencies: {
            $0.machineClient.disconnect = { disconnected.setValue(true) }
        }

        await store.send(\.login.disconnectTapped)
        await store.receive(\.login.delegate.disconnectRequested) {
            $0 = .connect(ConnectFeature.State())
        }
        await store.finish()
        #expect(disconnected.value)
    }

    /// The login screen is the same after connecting and after the machine logged the user out,
    /// apart from its message.
    @Test(arguments: [nil, AppFeature.machineLoggedOutMessage])
    func idleLoginScreenReleasesTheMachine(message: String?) async {
        let clock = TestClock()
        let disconnects = LockIsolated(0)
        let store = TestStore(initialState: .login(LoginFeature.State(message: message))) {
            AppFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.machineClient.disconnect = { disconnects.withValue { $0 += 1 } }
        }

        await store.send(\.login.task)
        await clock.advance(by: .milliseconds(29_999))
        #expect(disconnects.value == 0)
        await clock.advance(by: .milliseconds(1))
        await store.receive(\.login.delegate.idleTimedOut) {
            $0 = .connect(ConnectFeature.State(notice: .releasedWhenIdle))
        }
        await store.finish()
        #expect(disconnects.value == 1)
        #expect(
            ConnectFeature.Notice.releasedWhenIdle.message
                == "Disconnected because the login screen was not used."
        )
    }

    @Test func loginSucceedsBeforeTheIdleLimit() async {
        let clock = TestClock()
        let store = TestStore(
            initialState: .login(LoginFeature.State(name: "alice", pin: "1234"))
        ) {
            AppFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.machineClient.login = { _, _ in 50 }
        }

        await store.send(\.login.task)
        #expect(await clock.isBeingWaitedOn)
        await clock.advance(by: .seconds(29))
        await store.send(\.login.loginTapped) { $0.modify(\.login) { $0.isWorking = true } }
        await store.receive(\.login.loggedIn)
        await store.receive(\.login.delegate.authenticated) {
            $0 = .shop(ShopFeature.State(name: "ALICE", balance: 50))
        }

        // Any release would call `disconnect`, which this test does not allow.
        await clock.advance(by: .seconds(30))
        #expect(store.state.is(\.shop))
    }
}
