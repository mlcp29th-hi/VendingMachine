import ComposableArchitecture

/// Tells when the user arrives at the machine, even if iOS has to start the app to do so.
@DependencyClient
struct BeaconClient: Sendable {
    /// Starts watching for the beacon, and asks for location access if the user has not decided yet.
    var events: @Sendable () -> AsyncStream<BeaconEvent> = { .finished }
    var authorization: @Sendable () async -> LocationAccess = { .notDetermined }
    /// Stops watching, also for when the app is closed.
    var stop: @Sendable () async -> Void
}

enum BeaconEvent: Equatable {
    case arrived
    case left
}

enum LocationAccess: Equatable {
    case notDetermined
    case denied
    /// Not enough: iOS then reports beacons only while the app is open.
    case whenInUse
    case always
}

extension BeaconClient: DependencyKey {
    static let previewValue = Self(
        events: { .never },
        authorization: { .always },
        stop: {}
    )

    // The Simulator cannot detect beacons.
    static let liveValue: BeaconClient = {
        #if targetEnvironment(simulator)
        previewValue
        #else
        .live(.vm07)
        #endif
    }()

    static let testValue = Self()
}

extension DependencyValues {
    var beaconClient: BeaconClient {
        get { self[BeaconClient.self] }
        set { self[BeaconClient.self] = newValue }
    }
}
