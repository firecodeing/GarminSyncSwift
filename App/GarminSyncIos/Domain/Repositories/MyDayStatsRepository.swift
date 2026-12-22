import Foundation

// sourcery: AutoMockable
@MainActor
protocol MyDayStatsRepository {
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
    /// HRV samples at or after `since`, ascending by timestamp.
    func hrvSamples(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.HrvPoint]
}
