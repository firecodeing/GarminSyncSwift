import Domain
import Foundation

import Persistence
import SQLiteData

/// Actor-isolated My Day stats queries.
extension SyncPersistenceService: MyDayStatsRepository {
    public func lastSyncDate(deviceId: String) async -> Date? {
        let fetched: Device? = (try? read { db in
            try Self.findDevice(in: db, deviceId: deviceId)
        }) ?? nil
        guard let device = fetched else { return nil }
        return device.lastSyncDate
    }

    public func latestSleepSession(deviceId: String) async -> MyDayStatsSnapshot.SleepSession? {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return nil }
        guard
            let session = fetchRows(
                SleepSession.where { $0.deviceID.eq(uuid) }.order { $0.startDate.desc() }.limit(1)
            ).first else { return nil }
        return Self.mapSleepSession(session)
    }

    public func latestSleepAssessment(deviceId: String) async -> MyDayStatsSnapshot.SleepAssessment? {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return nil }
        guard
            let entry = fetchRows(
                SleepAssessmentEntry.where { $0.deviceID.eq(uuid) }.order { $0.date.desc() }.limit(1)
            ).first else { return nil }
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
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return [] }
        // The night is bounded by the session; when the session has no end
        // date, a 24 h window after the start is used.
        let nightEnd = session.endDate ?? session.startDate.addingTimeInterval(24 * 60 * 60)
        return fetchRows(
            SleepStageEvent
                .where { $0.deviceID.eq(uuid) && $0.startDate >= session.startDate }
                .where { $0.startDate <= nightEnd }
                .order { $0.startDate.asc() }
        ).map {
            MyDayStatsSnapshot.SleepStageEvent(
                startDate: $0.startDate,
                endDate: $0.endDate,
                stage: $0.stage.rawValue
            )
        }
    }

    public func recentSleepSessions(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.SleepSession] {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return [] }
        return fetchRows(
            SleepSession.where { $0.deviceID.eq(uuid) && $0.startDate >= since }
                .order { $0.startDate.asc() }
        ).map { Self.mapSleepSession($0) }
    }

    public func bodyBatterySamples(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.BodyBatteryPoint] {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return [] }
        return fetchRows(
            BodyBatterySample
                .where { $0.deviceID.eq(uuid) && $0.timestamp >= since }
                .order { $0.timestamp.asc() }
        ).compactMap {
            guard let level = $0.level else { return nil }
            return MyDayStatsSnapshot.BodyBatteryPoint(timestamp: $0.timestamp, level: level)
        }
    }

    public func stressSamples(deviceId: String, from: Date, to: Date) async -> [MyDayStatsSnapshot.StressPoint] {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return [] }
        return fetchRows(
            StressSample
                .where { $0.deviceID.eq(uuid) && $0.timestamp >= from && $0.timestamp <= to }
                .order { $0.timestamp.asc() }
        ).map {
            MyDayStatsSnapshot.StressPoint(timestamp: $0.timestamp, value: $0.value)
        }
    }

    public func activityMarkers(deviceId: String, from: Date, to: Date) async -> [MyDayStatsSnapshot.ActivityMarker] {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return [] }
        return fetchRows(
            Workout
                .where { $0.deviceID.eq(uuid) && $0.startDate >= from && $0.startDate <= to }
                .order { $0.startDate.asc() }
        ).map {
            MyDayStatsSnapshot.ActivityMarker(date: $0.startDate, title: $0.sport ?? $0.title)
        }
    }

    public func latestHrvSummary(deviceId: String) async -> MyDayStatsSnapshot.HrvSummary? {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return nil }
        guard
            let entry = fetchRows(
                HrvSummaryEntry.where { $0.deviceID.eq(uuid) }.order { $0.date.desc() }.limit(1)
            ).first else { return nil }
        return Self.mapHrvSummary(entry)
    }

    public func hrvSummary(deviceId: String, forDay day: Date) async -> MyDayStatsSnapshot.HrvSummary? {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return nil }
        // The summary belongs to the calendar day of its FIT timestamp; the
        // day arithmetic goes through Calendar so DST transitions stay safe.
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
        guard
            let entry = fetchRows(
                HrvSummaryEntry
                    .where { $0.deviceID.eq(uuid) && $0.date >= start && $0.date < end }
                    .order { $0.date.desc() }
                    .limit(1)
            ).first else { return nil }
        return Self.mapHrvSummary(entry)
    }

    public func hrvSamples(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.HrvPoint] {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return [] }
        return fetchRows(
            HrvSample.where { $0.deviceID.eq(uuid) && $0.timestamp >= since }
                .order { $0.timestamp.asc() }
        ).map {
            MyDayStatsSnapshot.HrvPoint(timestamp: $0.timestamp, value: $0.value)
        }
    }

    public func restingHeartRateEntries(
        deviceId: String,
        since: Date
    ) async -> [MyDayStatsSnapshot.RestingHeartRateEntry] {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return [] }
        return fetchRows(
            RestingHeartRateEntry
                .where { $0.deviceID.eq(uuid) && $0.date >= since }
                .order { $0.date.asc() }
        ).map {
            MyDayStatsSnapshot.RestingHeartRateEntry(
                date: $0.date,
                restingHeartRate: $0.restingHeartRate,
                currentDayRestingHeartRate: $0.currentDayRestingHeartRate
            )
        }
    }

    public func latestGoals(deviceId: String) async -> MyDayStatsSnapshot.Goals? {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return nil }
        // Daily goals only: an explicitly disabled or non-daily goal never
        // drives the dashboard's daily gauges. Watch records often omit
        // `enabled` and `recurrence`; both default to enabled and daily.
        let goals = fetchRows(GoalEntry.where { $0.deviceID.eq(uuid) })
            .filter {
                ($0.enabled ?? true) && ($0.recurrence ?? GoalEntry.dailyRecurrenceRawValue) == GoalEntry
                    .dailyRecurrenceRawValue
            }
        let stepsGoal = goals
            .first { $0.type == .steps }.flatMap { ($0.value ?? $0.targetValue).map { Int($0) } }
        let activeEnergyGoal = goals
            .first { $0.type == .calories }.flatMap { ($0.value ?? $0.targetValue).map { Int($0) } }
        guard stepsGoal != nil || activeEnergyGoal != nil else { return nil }
        return MyDayStatsSnapshot.Goals(stepsGoal: stepsGoal, activeEnergyGoal: activeEnergyGoal)
    }

    public func latestVo2Max(deviceId: String) async -> MyDayStatsSnapshot.Vo2MaxEntry? {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return nil }
        // Newest first; records without a value carry no estimate, so
        // they are skipped rather than allowed to hide an older value.
        let entries = fetchRows(
            Vo2MaxSample.where { $0.deviceID.eq(uuid) }.order { $0.timestamp.desc() }
        ).compactMap { sample -> MyDayStatsSnapshot.Vo2MaxEntry? in
            guard let value = sample.vo2Max else { return nil }
            return MyDayStatsSnapshot.Vo2MaxEntry(
                value: value,
                category: sample.category.flatMap { Self.mapVo2MaxCategory($0) }
            )
        }
        return entries.first
    }

    private static func mapVo2MaxCategory(_ category: Vo2MaxSample.Category) -> MyDayStatsSnapshot.Vo2MaxCategory {
        switch category {
        case .generic:
            return .generic
        case .cycling:
            return .cycling
        }
    }

    private static func mapHrvSummary(_ entry: HrvSummaryEntry) -> MyDayStatsSnapshot.HrvSummary {
        MyDayStatsSnapshot.HrvSummary(
            weeklyAverage: entry.weeklyAverage,
            lastNightAverage: entry.lastNightAverage,
            baselineLowUpper: entry.baselineLowUpper,
            baselineBalancedLower: entry.baselineBalancedLower,
            baselineBalancedUpper: entry.baselineBalancedUpper
        )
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
