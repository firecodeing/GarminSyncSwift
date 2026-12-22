import Foundation

// sourcery: AutoMockable
@MainActor
protocol HealthStatsRepository {
    /// The most recent synced heart-rate sample for the device, or nil when
    /// no sample with a heart-rate value exists.
    func latestHeartRate(deviceId: String) async -> HeartRatePoint?
    /// Heart-rate samples at or after `since`, ascending by timestamp.
    func heartRateHistory(deviceId: String, since: Date) async -> [HeartRatePoint]
    /// Per-calendar-day activity totals at or after `since`.
    func dailyActivityTotals(deviceId: String, since: Date) async -> [DailyActivityTotal]
    /// Sleep sessions at or after `since`, ascending by start date, with
    /// stage durations converted from seconds to minutes.
    func sleepSessionTotals(deviceId: String, since: Date) async -> [SleepSessionTotal]
    /// HRV samples at or after `since`, ascending by timestamp.
    func hrvPoints(deviceId: String, since: Date) async -> [HrvPoint]
}
