import Foundation

// sourcery: AutoMockable
/// Health-stats query contract. Signatures are already `async`; the
/// conforming persistence owner is an actor, so the protocol is not
/// Main-actor-isolated and inherits `Sendable`.
public protocol HealthStatsRepository: Sendable {
    /// The most recent synced heart-rate sample for the device, or nil when
    /// no sample with a heart-rate value exists.
    func latestHeartRate(deviceId: String) async -> HeartRatePoint?
    /// Heart-rate samples at or after `since`, ascending by timestamp.
    func heartRateHistory(deviceId: String, since: Date) async -> [HeartRatePoint]
    /// Raw activity samples at or after `since`, ascending by timestamp,
    /// with same-timestamp stored rows constructed GB-style (the additive
    /// fields summed across the rows sharing a timestamp).
    func activitySampleHistory(deviceId: String, since: Date) async -> [ActivitySamplePoint]
    /// Per-calendar-day activity totals at or after `since`.
    func dailyActivityTotals(deviceId: String, since: Date) async -> [DailyActivityTotal]
    /// Sleep sessions at or after `since`, ascending by start date, with
    /// stage durations converted from seconds to minutes.
    func sleepSessionTotals(deviceId: String, since: Date) async -> [SleepSessionTotal]
    /// HRV samples at or after `since`, ascending by timestamp.
    func hrvPoints(deviceId: String, since: Date) async -> [HrvPoint]
}
