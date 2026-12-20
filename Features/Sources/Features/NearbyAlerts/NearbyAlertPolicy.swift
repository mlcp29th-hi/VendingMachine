// 決定要不要發出走近通知的規則：上次通知或上次連線後，要隔多久才能再通知。
// 這裡只有純粹的計算，方便單元測試。

import Foundation

/// 再次通知使用者附近有販賣機之前，要等待多久。
enum RepeatLimit: String, CaseIterable {
    case thirtyMinutes
    case oneMinute
    case noLimit

    /// 間隔的秒數。
    var seconds: TimeInterval {
        switch self {
        case .thirtyMinutes: 30 * 60
        case .oneMinute: 60
        // 不限制時仍留 5 秒，因為 iOS 有時會在同一秒內回報同一次走近兩次。
        case .noLimit: 5
        }
    }
}

/// 決定這次走近是否要發出通知。
enum NearbyAlertPolicy {
    /// 距離上次通知或上次連線已經超過間隔，才允許通知。
    ///
    /// - Parameter quietSince: 上次發出通知，或上次連線開始或結束的時間。
    static func allowsAlert(at now: Date, quietSince: Date?, limit: RepeatLimit) -> Bool {
        // 時間在未來代表手機的時鐘被改過，這個紀錄沒有參考價值。
        guard let quietSince, quietSince <= now else { return true }
        return now.timeIntervalSince(quietSince) >= limit.seconds
    }
}
