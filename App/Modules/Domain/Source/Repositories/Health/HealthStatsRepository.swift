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
    /// Per-calendar-day activity totals at or after `since`. Derived from
    /// the raw cumulative monitoring rows by the shared
    /// ``MonitoringDerivation``: per day and metric, the MAX of the day's
    /// derived values (never a sum of the day's raw records).
    func dailyActivityTotals(deviceId: String, since: Date) async -> [DailyActivityTotal]
    /// Derived cumulative activity points at or after `since`, ascending by
    /// timestamp: the per-timestamp cross-bucket sums of the raw cumulative
    /// counters (``MonitoringDerivation``), with no-data (zero) values
    /// mapped to nil. Implemented by every conformer through the ONE shared
    /// derivation so app and widget can never diverge.
    func activitySampleHistory(deviceId: String, since: Date) async -> [ActivitySamplePoint]
    /// Sleep sessions at or after `since`, ascending by start date, with
    /// stage durations converted from seconds to minutes.
    func sleepSessionTotals(deviceId: String, since: Date) async -> [SleepSessionTotal]
    /// HRV samples at or after `since`, ascending by timestamp.
    func hrvPoints(deviceId: String, since: Date) async -> [HrvPoint]
    /// Watch-reported HRV summary entries at or after `since`, ascending by
    /// date: the nightly values the insights pipeline reads.
    func hrvSummaryEntries(deviceId: String, since: Date) async -> [HrvSummaryPoint]
    /// Watch-reported resting heart-rate entries at or after `since`,
    /// ascending by date: the nightly values the insights pipeline reads.
    func restingHeartRateEntries(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.RestingHeartRateEntry]
}
