import UIKit
import UserNotifications

extension NotificationClient {
    static func live() -> Self {
        Self(
            requestAuthorization: {
                let center = UNUserNotificationCenter.current()
                return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            },
            isAuthorized: {
                let settings = await UNUserNotificationCenter.current().notificationSettings()
                return settings.authorizationStatus == .authorized
            },
            post: { alert in
                let content = UNMutableNotificationContent()
                content.title = alert.title
                content.body = alert.body
                content.sound = .default
                let request = UNNotificationRequest(
                    identifier: NotificationTaps.alertID, content: content, trigger: nil
                )
                // Fails only when notifications are not allowed, which the settings explain.
                try? await UNUserNotificationCenter.current().add(request)
            },
            taps: { NotificationTaps.shared.stream },
            isAppActive: { await MainActor.run { UIApplication.shared.applicationState == .active } }
        )
    }
}

/// Receives taps from iOS. `stream` is for one listener, and keeps taps until it listens.
final class NotificationTaps: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationTaps()
    /// Always the same, so that a new alert replaces the old one.
    static let alertID = "machineNearby"

    let stream: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation

    private override init() {
        (stream, continuation) = AsyncStream.makeStream()
    }

    /// Must be called before the app finishes launching, or the tap that starts it is lost.
    func startReceiving() {
        UNUserNotificationCenter.current().delegate = self
    }

    // The `async` version returns on a background thread, where UIKit does not allow it.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
            response.notification.request.identifier == Self.alertID
        {
            continuation.yield()
        }
        completionHandler()
    }
}
