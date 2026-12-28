#if DEBUG
import Foundation
import Persistence
import SQLiteData
import Testing
@testable import Data
@testable import Domain

/// The persistence owner is an actor: row assertions run through
/// `withDatabase`, which fetches on the actor and returns only
/// `Sendable` projections — the database queue never leaves it.
@Suite(.serialized)
struct DebugDataTests {
    private let deviceId = "debug-device-1"
    private let deviceName = "Debug Watch"

    /// Fixed "now": local noon on an arbitrary day, so all day windows and
    /// the morning-dated watch entries are deterministic.
    private var fixedNow: Date {
        let day = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        return Calendar.current.date(byAdding: .hour, value: 12, to: day) ?? day
    }

    private func makeService() throws -> SyncPersistenceService {
        try SyncPersistenceService(database: PersistenceDatabase.makeQueue())
    }

    private func seed(_ service: SyncPersistenceService) async {
        await service.insertExampleData(deviceId: deviceId, deviceName: deviceName, now: fixedNow)
    }

    private func rowCount<M: Table>(_ type: M.Type, in service: SyncPersistenceService) async throws -> Int
        where M.QueryOutput == M
    {
        try await service.withDatabase { db in
            try type.all.fetchAll(db).count
        }
    }

    /// Fetches every row of `type` from both services as sorted strings and
    /// reports whether the two projections are identical.
    private func seededRows<M: Table & Sendable>(
        _ type: M.Type,
        first: SyncPersistenceService,
        second: SyncPersistenceService,
        map: @Sendable (M) -> String
    ) async throws -> Bool where M.QueryOutput == M {
        func fetch(_ service: SyncPersistenceService) async throws -> [String] {
            try await service.withDatabase { db in
                try type.all.fetchAll(db).map(map).sorted()
            }
        }
        let firstRows = try await fetch(first)
        let secondRows = try await fetch(second)
        return firstRows == secondRows
    }

    /// String form of an optional value for row projections.
    private func debugString<T>(_ value: T?) -> String {
        value.map { "\($0)" } ?? "nil"
    }

    /// Inserts one row into every model that `clearAllData` must cover but
    /// the example-data seed does not produce, so the cleared-count
    /// assertions are not vacuous.
    private func seedClearAllCoverageRows(_ service: SyncPersistenceService) async throws {
        try await service.withDatabase { db in
            let session = EstimatedSleepSession(onset: Date(), end: Date())
            try EstimatedSleepSession.insert { session }.execute(db)
            try EstimatedSleepStageSpan.insert {
                EstimatedSleepStageSpan(
                    sessionID: session.id,
                    startDate: Date(),
                    endDate: Date(),
                    stage: .deep
                )
            }.execute(db)
            try SleepRestlessMomentsSample.insert {
                SleepRestlessMomentsSample(timestamp: Date())
            }.execute(db)
            try RawSleepMinute.insert { RawSleepMinute(time: Date(), kind: .raw) }.execute(db)
            try WorkoutTimeInZone.insert { WorkoutTimeInZone() }.execute(db)
            try HrZoneConfigEntry.insert { HrZoneConfigEntry() }.execute(db)
            try DeviceBatterySampleEntry.insert {
                DeviceBatterySampleEntry(timestamp: Date(), level: 80)
            }.execute(db)
            try GoalEntry.insert { GoalEntry(type: .steps) }.execute(db)
            try UserProfileEntry.insert { UserProfileEntry() }.execute(db)
            try Vo2MaxSample.insert { Vo2MaxSample(timestamp: Date()) }.execute(db)
            try HillScoreSample.insert { HillScoreSample(timestamp: Date()) }.execute(db)
            try TrainingReadinessSample.insert {
                TrainingReadinessSample(timestamp: Date())
            }.execute(db)
            try RecoveryTimeSample.insert { RecoveryTimeSample(timestamp: Date()) }.execute(db)
            try EnduranceScoreSample.insert { EnduranceScoreSample(timestamp: Date()) }.execute(db)
            try FunctionalMetricsSample.insert {
                FunctionalMetricsSample(timestamp: Date())
            }.execute(db)
            try TrainingStatusSample.insert { TrainingStatusSample(timestamp: Date()) }.execute(db)
            try DiveReadinessSample.insert { DiveReadinessSample(timestamp: Date()) }.execute(db)
        }
    }

    @Test
    func seedingCreatesRowsInEverySeededModel() async throws {
        let service = try makeService()
        await seed(service)

        #expect(try await rowCount(Device.self, in: service) == 1)
        #expect(try await rowCount(ActivitySample.self, in: service) > 0)
        #expect(try await rowCount(SleepSession.self, in: service) == 36)
        #expect(try await rowCount(SleepStageEvent.self, in: service) > 0)
        #expect(try await rowCount(SleepAssessmentEntry.self, in: service) == 36)
        #expect(try await rowCount(BodyBatterySample.self, in: service) > 0)
        #expect(try await rowCount(StressSample.self, in: service) > 0)
        #expect(try await rowCount(HrvSample.self, in: service) > 0)
        #expect(try await rowCount(HrvSummaryEntry.self, in: service) > 0)
        #expect(try await rowCount(RestingHeartRateEntry.self, in: service) == 36)
    }

    /// The activity totals cover the full insight fetch window: at least 14
    /// distinct calendar days ending today, each carrying the cumulative
    /// daily counters.
    @Test
    func seededActivityCoversInsightWindowWithCumulativeCounters() async throws {
        let service = try makeService()
        await seed(service)

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: fixedNow)
        let since = calendar.date(byAdding: .day, value: -InsightData.fetchDaysBack, to: today) ?? today
        let totals = await service.dailyActivityTotals(deviceId: deviceId, since: since)
        #expect(totals.count >= 14)
        #expect(totals.map(\.date).max() == today)
        for total in totals {
            #expect(total.steps != nil)
            #expect(total.calories != nil)
            #expect((total.steps ?? 0) >= 5_500)
        }
    }

    @Test
    func seededSleepEventsStayWithinSessionBounds() async throws {
        let service = try makeService()
        await seed(service)

        let data = try await service.withDatabase { db -> (
            sessions: [(start: Date, end: Date?, deep: Double, light: Double, rem: Double, awake: Double)],
            events: [(stage: String, start: Date, end: Date)]
        ) in
            let sessions = try SleepSession.all.fetchAll(db).map {
                ($0.startDate, $0.endDate, $0.deepDuration, $0.lightDuration, $0.remDuration, $0.awakeDuration)
            }
            let events = try SleepStageEvent.all.fetchAll(db).map {
                ($0.stage.rawValue, $0.startDate, $0.endDate)
            }
            return (sessions, events)
        }
        let sessions = data.sessions
        let events = data.events
        #expect(sessions.count == 36)
        #expect(!events.isEmpty)
        // The sessions span the full fetch window, the latest one ending
        // this morning.
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: fixedNow)
        var coveredDays: Set<Date> = []
        for session in sessions {
            coveredDays.insert(calendar.startOfDay(for: session.start))
            if let end = session.end { coveredDays.insert(calendar.startOfDay(for: end)) }
        }
        #expect(coveredDays.count >= 14)
        #expect(coveredDays.max() == today)
        let validStages = ["awake", "light", "deep", "rem"]
        for event in events {
            #expect(validStages.contains(event.stage))
            let contained = sessions.contains { session in
                guard let end = session.end else { return false }
                return event.start >= session.start && event.end <= end
            }
            #expect(contained)
        }
        for session in sessions {
            guard let end = session.end else { continue }
            let nightEvents = events
                .filter { $0.start >= session.start && $0.start <= end }
                .sorted { $0.start < $1.start }
            #expect(!nightEvents.isEmpty)
            var deep = 0.0
            var light = 0.0
            var rem = 0.0
            var awake = 0.0
            for event in nightEvents {
                let duration = event.end.timeIntervalSince(event.start)
                switch event.stage {
                case "deep": deep += duration
                case "light": light += duration
                case "rem": rem += duration
                default: awake += duration
                }
            }
            #expect(abs(session.deep - deep) < 0.001)
            #expect(abs(session.light - light) < 0.001)
            #expect(abs(session.rem - rem) < 0.001)
            #expect(abs(session.awake - awake) < 0.001)
        }
    }

    /// Every seeded night has an attributable watch entry: the insights
    /// pipeline reads nightly HRV and RHR from the watch-reported entries,
    /// so each seeded night must map to a value through day-level
    /// attribution (the entries are dated the following morning).
    @Test
    func seededNightsHaveAttributableWatchEntries() async throws {
        let service = try makeService()
        await seed(service)

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: fixedNow)
        let since = calendar.date(byAdding: .day, value: -InsightData.fetchDaysBack, to: today) ?? today
        let sessions = await service.sleepSessionTotals(deviceId: deviceId, since: since)
        let summaries = await service.hrvSummaryEntries(deviceId: deviceId, since: since)
        let restingRates = await service.restingHeartRateEntries(deviceId: deviceId, since: since)
        let data = InsightData(
            calendar: calendar,
            today: today,
            sessions: sessions,
            watchHrvSummaries: summaries,
            watchRestingHeartRates: restingRates,
            activity: []
        )

        for nightOffset in stride(from: InsightData.fetchDaysBack - 1, through: 0, by: -1) {
            guard
                let evening = calendar.date(byAdding: .day, value: -(nightOffset + 1), to: fixedNow) else
            {
                continue
            }
            let night = calendar.startOfDay(for: evening)
            #expect(data.nightlyHrv[night] != nil, "night starting \(evening) has no watch HRV value")
            #expect(data.nightlyRhr[night] != nil, "night starting \(evening) has no watch RHR value")
        }
    }

    /// The seeded store is sufficient for the existing insights to appear:
    /// a complete baseline with a readiness score and training load, at least
    /// one insight per section, and non-empty chart series.
    @Test
    func seededExampleDataProducesInsights() async throws {
        let service = try makeService()
        await seed(service)

        let snapshot = await HealthInsights(repository: service).execute(deviceId: deviceId, now: fixedNow)

        #expect(snapshot.baselineComplete == true)
        #expect(snapshot.readiness != nil)
        #expect(snapshot.trainingLoad != nil)
        #expect(snapshot.deepSleepDebt != nil, "expected the reduced recent deep sleep to fire")
        #expect(snapshot.recoveryGap != nil, "expected the post-hard-day HRV suppression to fire")
        #expect(
            snapshot.deepSleepDebt != nil || snapshot.sleepPerformance != nil
                || snapshot.remTrend != nil || snapshot.sleepRegularity != nil,
            "expected at least one sleep insight"
        )
        #expect(
            snapshot.intensityDistribution != nil || snapshot.recoveryGap != nil
                || snapshot.consistency != nil || snapshot.weeklyStructure != nil,
            "expected at least one activity insight"
        )
        #expect(!snapshot.deepSleepNights.isEmpty)
        #expect(!snapshot.remNights.isEmpty)
        #expect(!snapshot.workloadDays.isEmpty)
        #expect(!snapshot.intensityDays.isEmpty)
        #expect(!snapshot.nocturnalHrv.isEmpty)
    }

    /// Identical seeds produce identical rows in every seeded model.
    @Test
    func seededExampleDataIsDeterministic() async throws {
        let first = try makeService()
        let second = try makeService()
        await seed(first)
        await seed(second)

        #expect(try await seededRows(Device.self, first: first, second: second) { device in
            [
                device.deviceId, device.name, debugString(device.lastSyncDate),
                debugString(device.batteryLevel),
            ].joined(separator: "|")
        })
        #expect(try await seededRows(ActivitySample.self, first: first, second: second) { sample in
            [
                debugString(sample.timestamp), debugString(sample.heartRate), debugString(sample.calories),
                debugString(sample.activeCalories), debugString(sample.steps), debugString(sample.distance),
                debugString(sample.ascent), debugString(sample.moderateActivityMinutes),
                debugString(sample.vigorousActivityMinutes),
            ].joined(separator: "|")
        })
        #expect(try await seededRows(SleepSession.self, first: first, second: second) { session in
            [
                debugString(session.startDate), debugString(session.endDate), debugString(session.deepDuration),
                debugString(session.lightDuration), debugString(session.remDuration),
                debugString(session.awakeDuration), debugString(session.overallScore),
            ].joined(separator: "|")
        })
        #expect(try await seededRows(SleepStageEvent.self, first: first, second: second) { event in
            [
                debugString(event.startDate), debugString(event.endDate), event.stage.rawValue,
            ].joined(separator: "|")
        })
        #expect(try await seededRows(SleepAssessmentEntry.self, first: first, second: second) { entry in
            [
                debugString(entry.date), debugString(entry.overallScore), debugString(entry.deepScore),
                debugString(entry.lightScore), debugString(entry.remScore), debugString(entry.awakeScore),
                debugString(entry.durationScore), debugString(entry.qualityScore),
                debugString(entry.recoveryScore),
            ].joined(separator: "|")
        })
        #expect(try await seededRows(BodyBatterySample.self, first: first, second: second) { sample in
            [debugString(sample.timestamp), debugString(sample.level)].joined(separator: "|")
        })
        #expect(try await seededRows(StressSample.self, first: first, second: second) { sample in
            [debugString(sample.timestamp), debugString(sample.value)].joined(separator: "|")
        })
        #expect(try await seededRows(HrvSample.self, first: first, second: second) { sample in
            [debugString(sample.timestamp), debugString(sample.value)].joined(separator: "|")
        })
        #expect(try await seededRows(HrvSummaryEntry.self, first: first, second: second) { entry in
            [
                debugString(entry.date), debugString(entry.weeklyAverage), debugString(entry.lastNightAverage),
                debugString(entry.baselineLowUpper), debugString(entry.baselineBalancedLower),
                debugString(entry.baselineBalancedUpper),
            ].joined(separator: "|")
        })
        #expect(try await seededRows(RestingHeartRateEntry.self, first: first, second: second) { entry in
            [
                debugString(entry.date), debugString(entry.restingHeartRate),
                debugString(entry.currentDayRestingHeartRate),
            ].joined(separator: "|")
        })
    }

    @Test
    func seededBodyBatteryRisesOvernight() async throws {
        let service = try makeService()
        await seed(service)

        let calendar = Calendar.current
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: fixedNow))
        let dayStart = calendar.startOfDay(for: yesterday)
        let morningEnd = dayStart.addingTimeInterval(7 * 3_600)
        let samples = try await service.withDatabase { db in
            try BodyBatterySample.all.fetchAll(db).map { ($0.timestamp, $0.level) }
        }
        let nightSamples = samples
            .filter { $0.0 >= dayStart && $0.0 < morningEnd }
            .sorted { $0.0 < $1.0 }
        #expect(!nightSamples.isEmpty)
        let firstLevel = try #require(nightSamples.first?.1)
        let peakLevel = try #require(nightSamples.compactMap(\.1).max())
        #expect(peakLevel > firstLevel)
    }

    @Test
    func insertExampleDataForRegisteredDeviceReturnsFalseWithoutRegistration() async throws {
        let service = try makeService()
        DeviceRegistrationStore().lastConnectedDeviceId = nil

        #expect(await service.insertExampleDataForRegisteredDevice(now: fixedNow) == false)
        #expect(try await service.withDatabase { db in
            try Device.all.fetchAll(db).isEmpty
        })
    }

    @Test
    func insertExampleDataForRegisteredDeviceSeedsRegisteredDevice() async throws {
        let service = try makeService()
        let registeredId = UUID()
        DeviceRegistrationStore().lastConnectedDeviceId = registeredId
        defer { DeviceRegistrationStore().lastConnectedDeviceId = nil }

        #expect(await service.insertExampleDataForRegisteredDevice(now: fixedNow) == true)
        let deviceIds = try await service.withDatabase { db in
            try Device.all.fetchAll(db).map(\.deviceId)
        }
        #expect(deviceIds == [registeredId.uuidString])
    }

    @Test
    func clearAllDataRemovesEveryRow() async throws {
        let service = try makeService()
        await seed(service)
        try await seedClearAllCoverageRows(service)

        try await service.clearAllData()

        #expect(try await rowCount(Device.self, in: service) == 0)
        #expect(try await rowCount(ActivitySample.self, in: service) == 0)
        #expect(try await rowCount(Workout.self, in: service) == 0)
        #expect(try await rowCount(WorkoutLap.self, in: service) == 0)
        #expect(try await rowCount(ActivityRecord.self, in: service) == 0)
        #expect(try await rowCount(SleepSession.self, in: service) == 0)
        #expect(try await rowCount(SleepStageEvent.self, in: service) == 0)
        #expect(try await rowCount(PaiScore.self, in: service) == 0)
        #expect(try await rowCount(StressSample.self, in: service) == 0)
        #expect(try await rowCount(BodyBatterySample.self, in: service) == 0)
        #expect(try await rowCount(Spo2Sample.self, in: service) == 0)
        #expect(try await rowCount(RespirationRateSample.self, in: service) == 0)
        #expect(try await rowCount(HrvSample.self, in: service) == 0)
        #expect(try await rowCount(RestingHeartRateEntry.self, in: service) == 0)
        #expect(try await rowCount(RestingMetabolicRateEntry.self, in: service) == 0)
        #expect(try await rowCount(SleepAssessmentEntry.self, in: service) == 0)
        #expect(try await rowCount(SleepDisruptionEntry.self, in: service) == 0)
        #expect(try await rowCount(HrvSummaryEntry.self, in: service) == 0)
        #expect(try await rowCount(WeightEntry.self, in: service) == 0)
        #expect(try await rowCount(BloodPressureEntry.self, in: service) == 0)
        #expect(try await rowCount(WorkoutTimeInZone.self, in: service) == 0)
        #expect(try await rowCount(HrZoneConfigEntry.self, in: service) == 0)
        #expect(try await rowCount(EstimatedSleepStageSpan.self, in: service) == 0)
        #expect(try await rowCount(EstimatedSleepSession.self, in: service) == 0)
        #expect(try await rowCount(SleepRestlessMomentsSample.self, in: service) == 0)
        #expect(try await rowCount(RawSleepMinute.self, in: service) == 0)
        #expect(try await rowCount(DeviceBatterySampleEntry.self, in: service) == 0)
        #expect(try await rowCount(GoalEntry.self, in: service) == 0)
        #expect(try await rowCount(UserProfileEntry.self, in: service) == 0)
        #expect(try await rowCount(Vo2MaxSample.self, in: service) == 0)
        #expect(try await rowCount(HillScoreSample.self, in: service) == 0)
        #expect(try await rowCount(TrainingReadinessSample.self, in: service) == 0)
        #expect(try await rowCount(RecoveryTimeSample.self, in: service) == 0)
        #expect(try await rowCount(EnduranceScoreSample.self, in: service) == 0)
        #expect(try await rowCount(FunctionalMetricsSample.self, in: service) == 0)
        #expect(try await rowCount(TrainingStatusSample.self, in: service) == 0)
        #expect(try await rowCount(DiveReadinessSample.self, in: service) == 0)
    }

    @Test
    func clearAllDataClearsRegistrationState() async throws {
        let service = try makeService()
        let store = DeviceRegistrationStore()
        store.lastConnectedDeviceId = UUID()
        await store.markDeviceRegistered()

        try await service.clearAllData()

        #expect(DeviceRegistrationStore().lastConnectedDeviceId == nil)
        #expect(!DeviceRegistrationStore().isDeviceRegistered)
        await store.forgetDevice()
    }
}
#endif
