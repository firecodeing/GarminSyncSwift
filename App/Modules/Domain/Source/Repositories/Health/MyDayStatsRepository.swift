import Foundation

// sourcery: AutoMockable
/// My Day stats query contract. Signatures are already `async`; the
/// conforming persistence owner is an actor, so the protocol is not
/// Main-actor-isolated and inherits `Sendable`.
public protocol MyDayStatsRepository: Sendable {
    /// Last sync date of the device, for the Summary header subtitle (D9),
    /// or nil when the device is unknown or never synced.
    func lastSyncDate(deviceId: String) async -> Date?
    /// The most recent sleep session, or nil when none is persisted.
    func latestSleepSession(deviceId: String) async -> MyDayStatsSnapshot.SleepSession?
    /// The most recent sleep assessment, or nil when none is persisted.
    func latestSleepAssessment(deviceId: String) async -> MyDayStatsSnapshot.SleepAssessment?
    /// Stage events of the given night, ascending by start date.
    func sleepStageEvents(
        deviceId: String,
        session: MyDayStatsSnapshot.SleepSession
    ) async -> [MyDayStatsSnapshot.SleepStageEvent]
    /// Sleep sessions at or after `since`, ascending by start date.
    func recentSleepSessions(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.SleepSession]
    /// Body-battery samples at or after `since`, ascending by timestamp.
    func bodyBatterySamples(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.BodyBatteryPoint]
    /// Stress samples within [from, to], ascending by timestamp.
    func stressSamples(deviceId: String, from: Date, to: Date) async -> [MyDayStatsSnapshot.StressPoint]
    /// Activity records within [from, to], ascending, for timeline markers.
    func activityMarkers(deviceId: String, from: Date, to: Date) async -> [MyDayStatsSnapshot.ActivityMarker]
    /// The most recent HRV summary entry, or nil when none is persisted.
    func latestHrvSummary(deviceId: String) async -> MyDayStatsSnapshot.HrvSummary?
    /// The HRV summary entry dated within the calendar day containing `day`
    /// (latest first), or nil when the watch reported no summary for that
    /// night.
    func hrvSummary(deviceId: String, forDay day: Date) async -> MyDayStatsSnapshot.HrvSummary?
    /// HRV samples at or after `since`, ascending by timestamp.
    func hrvSamples(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.HrvPoint]
    /// Watch-reported resting heart-rate entries at or after `since`,
    /// ascending by date.
    func restingHeartRateEntries(
        deviceId: String,
        since: Date
    ) async -> [MyDayStatsSnapshot.RestingHeartRateEntry]
    /// The user's daily goals synced by the watch in its GOALS file, or
    /// nil when none are persisted.
    func latestGoals(deviceId: String) async -> MyDayStatsSnapshot.Goals?
    /// The most recent VO2 Max estimate with a value, or nil when none
    /// is persisted.
    func latestVo2Max(deviceId: String) async -> MyDayStatsSnapshot.Vo2MaxEntry?
}
