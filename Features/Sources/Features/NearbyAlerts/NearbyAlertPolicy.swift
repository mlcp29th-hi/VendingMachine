import Foundation

/// How long to wait before telling the user again that a machine is nearby.
enum RepeatLimit: String, CaseIterable {
    case thirtyMinutes
    case oneMinute
    case noLimit

    var seconds: TimeInterval {
        switch self {
        case .thirtyMinutes: 30 * 60
        case .oneMinute: 60
        // iOS sometimes reports one arrival twice, in the same second.
        case .noLimit: 5
        }
    }
}

/// Decides whether an arrival is worth an alert.
enum NearbyAlertPolicy {
    /// - Parameter quietSince: When an alert was last shown, or a connection last started or ended.
    static func allowsAlert(at now: Date, quietSince: Date?, limit: RepeatLimit) -> Bool {
        // A date in the future means that the phone's clock was changed, so it says nothing.
        guard let quietSince, quietSince <= now else { return true }
        return now.timeIntervalSince(quietSince) >= limit.seconds
    }
}
