import ComposableArchitecture
import Foundation

/// Operates a vending machine over Bluetooth.
///
/// Commands that return an `Int` return the account's new balance. They throw `MachineError`.
@DependencyClient
struct MachineClient: Sendable {
    var scan: @Sendable () -> AsyncStream<ScanUpdate> = { .finished }
    var connect: @Sendable (_ id: DiscoveredMachine.ID) async throws -> Void
    var disconnect: @Sendable () async -> Void
    var events: @Sendable () -> AsyncStream<MachineEvent> = { .finished }
    var register: @Sendable (_ name: String, _ pin: String) async throws -> Int
    var login: @Sendable (_ name: String, _ pin: String) async throws -> Int
    var balance: @Sendable () async throws -> Int
    var buy: @Sendable (_ item: Int) async throws -> Int
    var logout: @Sendable () async throws -> Void
}

extension MachineClient: DependencyKey {
    static let previewValue = Self.simulated(
        latency: .milliseconds(300),
        dispensingTime: .milliseconds(3200),
        refundDelay: .milliseconds(800)
    )

    // The Simulator has no Bluetooth, so it gets the simulated machine.
    static let liveValue: MachineClient = {
        #if targetEnvironment(simulator)
        previewValue
        #else
        .live()
        #endif
    }()

    static let testValue = Self()
}

extension DependencyValues {
    var machineClient: MachineClient {
        get { self[MachineClient.self] }
        set { self[MachineClient.self] = newValue }
    }
}

struct DiscoveredMachine: Equatable, Identifiable {
    let id: UUID
    var name: String?

    var displayName: String {
        guard let name, !name.isEmpty else { return "Unnamed machine" }
        return name
    }
}

enum ScanUpdate: Equatable {
    case machines([DiscoveredMachine])
    case unavailable(BluetoothProblem)
}

enum BluetoothProblem: Equatable {
    case poweredOff
    case unauthorized
    case unsupported
}
