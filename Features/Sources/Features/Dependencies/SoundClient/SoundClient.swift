import ComposableArchitecture

/// Plays the app's sound effects.
@DependencyClient
struct SoundClient: Sendable {
    /// The sound of a coin going into the machine.
    var playCoin: @Sendable () async -> Void
}

extension SoundClient: DependencyKey {
    static let previewValue = Self(playCoin: {})

    static let liveValue = Self(playCoin: {})

    static let testValue = Self()
}

extension DependencyValues {
    var soundClient: SoundClient {
        get { self[SoundClient.self] }
        set { self[SoundClient.self] = newValue }
    }
}
