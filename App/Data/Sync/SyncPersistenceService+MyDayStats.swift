import Domain
import Foundation

import Persistence
import SQLiteData

/// Actor-isolated My Day stats queries.
extension SyncPersistenceService: MyDayStatsRepository {
    public func lastSyncDate(deviceId: String) async -> Date? {
        let fetched: Device? = (try? read { db in
            try Device.all.fetchAll(db).first { $0.deviceId == deviceId }
        }) ?? nil
        guard let device = fetched else { return nil }
        return device.lastSyncDate
    }

    public func latestSleepSession(deviceId: String) async -> MyDayStatsSnapshot.SleepSession? {
        guard
            let session = fetchRows(SleepSession.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
                .max(by: { $0.startDate < $1.startDate }) else { return nil }
        return Self.mapSleepSession(session)
    }

    public func latestSleepAssessment(deviceId: String) async -> MyDayStatsSnapshot.SleepAssessment? {
        guard
            let entry = fetchRows(SleepAssessmentEntry.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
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
        return fetchRows(SleepStageEvent.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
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
        fetchRows(SleepSession.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
            .filter { $0.startDate >= since }
            .sorted { $0.startDate < $1.startDate }
            .map { Self.mapSleepSession($0) }
    }

    public func bodyBatterySamples(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.BodyBatteryPoint] {
        fetchRows(BodyBatterySample.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
            .filter { $0.timestamp >= since && $0.level != nil }
            .sorted { $0.timestamp < $1.timestamp }
            .compactMap {
                guard let level = $0.level else { return nil }
                return MyDayStatsSnapshot.BodyBatteryPoint(timestamp: $0.timestamp, level: level)
            }
    }

    public func stressSamples(deviceId: String, from: Date, to: Date) async -> [MyDayStatsSnapshot.StressPoint] {
        fetchRows(StressSample.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
            .filter { $0.timestamp >= from && $0.timestamp <= to && $0.value != nil }
            .sorted { $0.timestamp < $1.timestamp }
            .compactMap {
                guard let value = $0.value else { return nil }
                return MyDayStatsSnapshot.StressPoint(timestamp: $0.timestamp, value: value)
            }
    }

    public func activityMarkers(deviceId: String, from: Date, to: Date) async -> [MyDayStatsSnapshot.ActivityMarker] {
        fetchRows(Workout.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
            .filter { $0.startDate >= from && $0.startDate <= to }
            .sorted { $0.startDate < $1.startDate }
            .map {
                MyDayStatsSnapshot.ActivityMarker(date: $0.startDate, title: $0.sport ?? $0.title)
            }
    }

    public func latestHrvSummary(deviceId: String) async -> MyDayStatsSnapshot.HrvSummary? {
        guard
            let entry = fetchRows(HrvSummaryEntry.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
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
        fetchRows(HrvSample.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
            .filter { $0.timestamp >= since && $0.value != nil }
            .sorted { $0.timestamp < $1.timestamp }
            .compactMap {
                guard let value = $0.value else { return nil }
                return MyDayStatsSnapshot.HrvPoint(timestamp: $0.timestamp, value: value)
            }
    }

    public func latestGoals(deviceId: String) async -> MyDayStatsSnapshot.Goals? {
        // Enabled daily goals only: a disabled or weekly goal never drives
        // the dashboard's daily gauges.
        let goals = fetchRows(GoalEntry.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
            .filter {
                ($0.enabled ?? false) && ($0.recurrence ?? GoalEntry.dailyRecurrenceRawValue) == GoalEntry
                    .dailyRecurrenceRawValue
            }
        let stepsGoal = goals
            .first { $0.type == GoalEntry.stepsTypeRawValue }?.value.map { Int($0) }
        let activeEnergyGoal = goals
            .first { $0.type == GoalEntry.caloriesTypeRawValue }?.value.map { Int($0) }
        guard stepsGoal != nil || activeEnergyGoal != nil else { return nil }
        return MyDayStatsSnapshot.Goals(stepsGoal: stepsGoal, activeEnergyGoal: activeEnergyGoal)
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
