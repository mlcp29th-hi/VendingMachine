// NotificationClient 的實作：用 UserNotifications 發出本機通知，並接收使用者點擊通知的事件。

import UIKit
import UserNotifications

extension NotificationClient {
    /// 實際發出通知的版本。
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
                // 只有通知權限沒開時才會失敗，設定畫面會說明，所以這裡忽略錯誤。
                try? await UNUserNotificationCenter.current().add(request)
            },
            taps: { NotificationTaps.shared.stream },
            isAppActive: { await MainActor.run { UIApplication.shared.applicationState == .active } }
        )
    }
}

/// 接收 iOS 傳來的通知點擊。`stream` 只給一個接收者，接收者出現前的點擊會先保留。
final class NotificationTaps: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationTaps()
    /// 通知的 ID 固定，讓新的通知取代舊的。
    static let alertID = "machineNearby"

    let stream: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation

    private override init() {
        (stream, continuation) = AsyncStream.makeStream()
    }

    /// 開始接收點擊。必須在 app 啟動完成前呼叫，否則啟動 app 的那次點擊會遺失。
    func startReceiving() {
        UNUserNotificationCenter.current().delegate = self
    }

    /// 使用者點了通知。
    ///
    /// 用 completion handler 版本，因為 `async` 版本會在背景執行緒返回，UIKit 不允許。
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
