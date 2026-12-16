import Foundation
import Testing

@testable import Features

struct NearbyAlertPolicyTests {
    private let noon = Date(timeIntervalSince1970: 1_800_000_000)

    private func allowsAlert(after seconds: TimeInterval, limit: RepeatLimit) -> Bool {
        NearbyAlertPolicy.allowsAlert(at: noon + seconds, quietSince: noon, limit: limit)
    }

    @Test(arguments: RepeatLimit.allCases)
    func firstAlert(limit: RepeatLimit) {
        #expect(NearbyAlertPolicy.allowsAlert(at: noon, quietSince: nil, limit: limit))
    }

    @Test func beaconReturnsSoonAfterAnAlert() {
        #expect(!allowsAlert(after: 29 * 60, limit: .thirtyMinutes))
    }

    @Test func limitHasPassed() {
        #expect(allowsAlert(after: 30 * 60, limit: .thirtyMinutes))
    }

    @Test func limitIsOffForARehearsal() {
        #expect(allowsAlert(after: 60, limit: .noLimit))
    }

    @Test(arguments: RepeatLimit.allCases)
    func oneArrivalIsReportedTwice(limit: RepeatLimit) {
        #expect(!allowsAlert(after: 0, limit: limit))
        #expect(!allowsAlert(after: 1, limit: limit))
    }

    @Test func noLimitIgnoresOnlyAFewSeconds() {
        #expect(!allowsAlert(after: 4.9, limit: .noLimit))
        #expect(allowsAlert(after: 5, limit: .noLimit))
    }

    @Test func limitIsShortened() {
        #expect(!allowsAlert(after: 59, limit: .oneMinute))
        #expect(allowsAlert(after: 60, limit: .oneMinute))
    }

    /// The phone's clock was set back since the date was stored.
    @Test(arguments: RepeatLimit.allCases)
    func storedDateIsInTheFuture(limit: RepeatLimit) {
        #expect(allowsAlert(after: -60, limit: limit))
    }
}
