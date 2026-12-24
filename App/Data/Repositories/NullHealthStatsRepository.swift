import Domain
import Foundation

/// Null repository used when SwiftData is unavailable. Not
/// Main-actor-isolated: the protocol is de-isolated and the struct is
/// Sendable by inference.
public struct NullHealthStatsRepository: HealthStatsRepository {
    public init() {}

    public func latestHeartRate(deviceId: String) async -> HeartRatePoint? {
        nil
    }

    public func heartRateHistory(deviceId: String, since: Date) async -> [HeartRatePoint] {
        []
    }

    public func dailyActivityTotals(deviceId: String, since: Date) async -> [DailyActivityTotal] {
        []
    }

    public func sleepSessionTotals(deviceId: String, since: Date) async -> [SleepSessionTotal] {
        []
    }

    public func hrvPoints(deviceId: String, since: Date) async -> [HrvPoint] {
        []
    }
}
