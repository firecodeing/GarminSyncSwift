import Domain
import Foundation

#if canImport(SwiftData)
import Persistence
import SwiftData

/// Actor-isolated My Day stats queries.
extension SyncPersistenceService: MyDayStatsRepository {
    public func lastSyncDate(deviceId: String) async -> Date? {
        guard let device = try? modelContext.fetch(FetchDescriptor<Device>()).first(where: {
            $0.deviceId == deviceId
        }) else { return nil }
        return device.lastSyncDate
    }

    public func latestSleepSession(deviceId: String) async -> MyDayStatsSnapshot.SleepSession? {
        guard
            let session = fetchRows(SleepSession.self, deviceId: deviceId, deviceKeyPath: \.device)
                .max(by: { $0.startDate < $1.startDate }) else { return nil }
        return Self.mapSleepSession(session)
    }

    public func latestSleepAssessment(deviceId: String) async -> MyDayStatsSnapshot.SleepAssessment? {
        guard
            let entry = fetchRows(SleepAssessmentEntry.self, deviceId: deviceId, deviceKeyPath: \.device)
                .max(by: { $0.date < $1.date }) else { return nil }
        return MyDayStatsSnapshot.SleepAssessment(
            overallScore: entry.overallScore,
            deepScore: entry.deepScore,
            lightScore: entry.lightScore,
            remScore: entry.remScore,
            awakeScore: entry.awakeScore
        )
    }

    public func sleepStageEvents(
        deviceId: String,
        session: MyDayStatsSnapshot.SleepSession
    ) async -> [MyDayStatsSnapshot.SleepStageEvent] {
        // The night is bounded by the session; when the session has no end
        // date, a 24 h window after the start is used.
        let nightEnd = session.endDate ?? session.startDate.addingTimeInterval(24 * 60 * 60)
        return fetchRows(SleepStageEvent.self, deviceId: deviceId, deviceKeyPath: \.device)
            .filter { $0.startDate >= session.startDate && $0.startDate <= nightEnd }
            .sorted { $0.startDate < $1.startDate }
            .map {
                MyDayStatsSnapshot.SleepStageEvent(
                    startDate: $0.startDate,
                    endDate: $0.endDate,
                    stage: $0.stage
                )
            }
    }

    public func recentSleepSessions(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.SleepSession] {
        fetchRows(SleepSession.self, deviceId: deviceId, deviceKeyPath: \.device)
            .filter { $0.startDate >= since }
            .sorted { $0.startDate < $1.startDate }
            .map { Self.mapSleepSession($0) }
    }

    public func bodyBatterySamples(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.BodyBatteryPoint] {
        fetchRows(BodyBatterySample.self, deviceId: deviceId, deviceKeyPath: \.device)
            .filter { $0.timestamp >= since && $0.level != nil }
            .sorted { $0.timestamp < $1.timestamp }
            .compactMap {
                guard let level = $0.level else { return nil }
                return MyDayStatsSnapshot.BodyBatteryPoint(timestamp: $0.timestamp, level: level)
            }
    }

    public func stressSamples(deviceId: String, from: Date, to: Date) async -> [MyDayStatsSnapshot.StressPoint] {
        fetchRows(StressSample.self, deviceId: deviceId, deviceKeyPath: \.device)
            .filter { $0.timestamp >= from && $0.timestamp <= to && $0.value != nil }
            .sorted { $0.timestamp < $1.timestamp }
            .compactMap {
                guard let value = $0.value else { return nil }
                return MyDayStatsSnapshot.StressPoint(timestamp: $0.timestamp, value: value)
            }
    }

    public func activityMarkers(deviceId: String, from: Date, to: Date) async -> [MyDayStatsSnapshot.ActivityMarker] {
        fetchRows(Workout.self, deviceId: deviceId, deviceKeyPath: \.device)
            .filter { $0.startDate >= from && $0.startDate <= to }
            .sorted { $0.startDate < $1.startDate }
            .map {
                MyDayStatsSnapshot.ActivityMarker(date: $0.startDate, title: $0.sport ?? $0.title)
            }
    }

    public func latestHrvSummary(deviceId: String) async -> MyDayStatsSnapshot.HrvSummary? {
        guard
            let entry = fetchRows(HrvSummaryEntry.self, deviceId: deviceId, deviceKeyPath: \.device)
                .max(by: { $0.date < $1.date }) else { return nil }
        return MyDayStatsSnapshot.HrvSummary(
            weeklyAverage: entry.weeklyAverage,
            lastNightAverage: entry.lastNightAverage,
            baselineLowUpper: entry.baselineLowUpper,
            baselineBalancedLower: entry.baselineBalancedLower,
            baselineBalancedUpper: entry.baselineBalancedUpper
        )
    }

    public func hrvSamples(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.HrvPoint] {
        fetchRows(HrvSample.self, deviceId: deviceId, deviceKeyPath: \.device)
            .filter { $0.timestamp >= since && $0.value != nil }
            .sorted { $0.timestamp < $1.timestamp }
            .compactMap {
                guard let value = $0.value else { return nil }
                return MyDayStatsSnapshot.HrvPoint(timestamp: $0.timestamp, value: value)
            }
    }

    /// All persisted rows of `type` linked to the device, or an empty list
    /// when the fetch fails so the UI can show its placeholder rows.
    private func fetchRows<M: PersistentModel>(
        _ type: M.Type,
        deviceId: String,
        deviceKeyPath: KeyPath<M, Device?>
    ) -> [M] {
        guard let rows = try? modelContext.fetch(FetchDescriptor<M>()) else { return [] }
        return rows.filter { $0[keyPath: deviceKeyPath]?.deviceId == deviceId }
    }

    private static func mapSleepSession(_ session: SleepSession) -> MyDayStatsSnapshot.SleepSession {
        MyDayStatsSnapshot.SleepSession(
            startDate: session.startDate,
            endDate: session.endDate,
            deepDuration: session.deepDuration,
            lightDuration: session.lightDuration,
            remDuration: session.remDuration,
            awakeDuration: session.awakeDuration,
            overallScore: session.overallScore
        )
    }
}
#endif
