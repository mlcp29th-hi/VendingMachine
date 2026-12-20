// 偵測使用者走近販賣機的介面。實際版本用 iBeacon，模擬器和測試則換成假的。

import ComposableArchitecture

/// 告訴 app 使用者走到了販賣機旁，即使 iOS 必須先啟動 app 也一樣。
@DependencyClient
struct BeaconClient: Sendable {
    /// 開始偵測 iBeacon；使用者還沒決定位置權限時會詢問。
    var events: @Sendable () -> AsyncStream<BeaconEvent> = { .finished }
    /// 目前的位置權限。
    var authorization: @Sendable () async -> LocationAccess = { .notDetermined }
    /// 停止偵測，app 關閉時也不再偵測。
    var stop: @Sendable () async -> Void
}

/// 走進或離開 iBeacon 的範圍。
enum BeaconEvent: Equatable {
    case arrived
    case left
}

/// 位置權限。
enum LocationAccess: Equatable {
    case notDetermined
    case denied
    /// 不夠：這時 iOS 只在 app 開著時回報 iBeacon。
    case whenInUse
    case always
}

extension BeaconClient: DependencyKey {
    static let previewValue = Self(
        events: { .never },
        authorization: { .always },
        stop: {}
    )

    // 模擬器無法偵測 iBeacon。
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
