// 發出走近通知、查詢通知權限、回報使用者點擊通知的介面，測試時換成假的。

import ComposableArchitecture

/// 顯示通知，並回報使用者點了通知。
@DependencyClient
struct NotificationClient: Sendable {
    /// 使用者還沒決定時詢問權限，回傳是否允許通知。
    var requestAuthorization: @Sendable () async -> Bool = { false }
    /// 是否允許通知。
    var isAuthorized: @Sendable () async -> Bool = { false }
    /// 發出通知，取代還在顯示的舊通知。
    var post: @Sendable (_ alert: NearbyAlert) async -> Void
    /// 使用者點擊通知的事件；在有人接收前的點擊（例如啟動 app 的那次）會先保留。
    var taps: @Sendable () -> AsyncStream<Void> = { .finished }
    /// app 是否正顯示在畫面上。
    var isAppActive: @Sendable () async -> Bool = { false }
}

/// 通知的標題和內容。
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
