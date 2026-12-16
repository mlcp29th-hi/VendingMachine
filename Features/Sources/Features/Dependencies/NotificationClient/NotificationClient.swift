import ComposableArchitecture

/// Shows notifications, and reports when the user taps one.
@DependencyClient
struct NotificationClient: Sendable {
    /// Asks the user if they have not decided yet. Returns whether notifications are allowed.
    var requestAuthorization: @Sendable () async -> Bool = { false }
    var isAuthorized: @Sendable () async -> Bool = { false }
    /// Replaces an alert that is still showing.
    var post: @Sendable (_ alert: NearbyAlert) async -> Void
    /// Keeps taps that arrive before anyone listens, such as the one that starts the app.
    var taps: @Sendable () -> AsyncStream<Void> = { .finished }
    /// Whether the app is on screen.
    var isAppActive: @Sendable () async -> Bool = { false }
}

struct NearbyAlert: Equatable {
    var title: String
    var body: String

    static let machineNearby = Self(
        title: "Vending machine nearby",
        body: "Tap to connect and buy."
    )
}

extension NotificationClient: DependencyKey {
    static let previewValue = Self(
        requestAuthorization: { true },
        isAuthorized: { true },
        post: { _ in },
        taps: { .never },
        isAppActive: { true }
    )

    static let liveValue = live()

    static let testValue = Self()
}

extension DependencyValues {
    var notificationClient: NotificationClient {
        get { self[NotificationClient.self] }
        set { self[NotificationClient.self] = newValue }
    }
}
