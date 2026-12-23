#if canImport(SwiftData)
#if DEBUG
import Foundation
import Persistence
import SwiftData
import Testing
@testable import GarminCore
@testable import GarminSyncIos

/// The persistence owner is an actor: row assertions run through
/// `withModelContext`, which fetches on the actor and returns only
/// `Sendable` projections — the `ModelContext` never leaves it.
@Suite(.serialized)
struct DebugDataTests {
    private let deviceId = "debug-device-1"
    private let deviceName = "Debug Watch"
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeService() -> SyncPersistenceService {
        SyncPersistenceService(configuration: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    private func seed(_ service: SyncPersistenceService) async {
        await service.insertExampleData(deviceId: deviceId, deviceName: deviceName, now: fixedNow)
    }

    private func rowCount<M: PersistentModel>(_ type: M.Type, in service: SyncPersistenceService) async throws -> Int {
        try await service.withModelContext { context in
            try context.fetch(FetchDescriptor<M>()).count
        }
    }

    /// Fetches every row of `type` from both services as sorted strings and
    /// reports whether the two projections are identical.
    private func seededRows<M: PersistentModel>(
        _ type: M.Type,
        first: SyncPersistenceService,
        second: SyncPersistenceService,
        map: (M) -> String
    ) async throws -> Bool {
        func fetch(_ service: SyncPersistenceService) async throws -> [String] {
            try await service.withModelContext { context in
                try context.fetch(FetchDescriptor<M>()).map(map).sorted()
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

    /// Runs `body` with the shared debug log recorder redirected into a
    /// fresh temporary directory, so clearing the store never touches the
    /// real log files. The prior enabled state and directory override are
    /// restored after a final file-executor barrier.
    private func withTemporaryLogRecorder(
        _ body: (DebugLogRecorder) async throws -> Void
    ) async throws {
        let recorder = DebugLogRecorder.shared
        let priorEnabled = recorder.isEnabled
        let priorOverride = recorder.directoryOverride
        let temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        recorder.directoryOverride = temporaryDirectory
        defer {
            recorder.isEnabled = priorEnabled
            recorder.directoryOverride = priorOverride
            try? FileManager.default.removeItem(at: temporaryDirectory)
        }
        try await body(recorder)
        await recorder.flushForTesting()
    }

    @Test
    func seedingCreatesRowsInEverySeededModel() async throws {
        let service = makeService()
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
    }

    /// The activity totals cover the full insight fetch window: at least 14
    /// distinct calendar days ending today, each carrying the cumulative
    /// daily counters.
    @Test
    func seededActivityCoversInsightWindowWithCumulativeCounters() async throws {
        let service = makeService()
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
        let service = makeService()
        await seed(service)

        let data = try await service.withModelContext { context -> (
            sessions: [(start: Date, end: Date?, deep: Double, light: Double, rem: Double, awake: Double)],
            events: [(stage: String, start: Date, end: Date)]
        ) in
            let sessions = try context.fetch(FetchDescriptor<SleepSession>()).map {
                ($0.startDate, $0.endDate, $0.deepDuration, $0.lightDuration, $0.remDuration, $0.awakeDuration)
            }
            let events = try context.fetch(FetchDescriptor<SleepStageEvent>()).map {
                ($0.stage, $0.startDate, $0.endDate)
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

    /// Every seeded night has at least two heart-rate samples inside the
    /// 22:00–06:00 nocturnal window, so the nightly resting heart rate is
    /// computable.
    @Test
    func seededNightsHaveNocturnalHeartRateSamples() async throws {
        let service = makeService()
        await seed(service)

        let samples = try await service.withModelContext { context in
            try context.fetch(FetchDescriptor<ActivitySample>()).compactMap { sample -> (Date, Int)? in
                guard let heartRate = sample.heartRate else { return nil }
                return (sample.timestamp, heartRate)
            }
        }
        let calendar = Calendar.current
        for nightOffset in stride(from: InsightData.fetchDaysBack - 1, through: 0, by: -1) {
            guard
                let evening = calendar.date(byAdding: .day, value: -(nightOffset + 1), to: fixedNow),
                let morning = calendar.date(byAdding: .day, value: -nightOffset, to: fixedNow) else { continue }
            let windowStart = calendar.startOfDay(for: evening).addingTimeInterval(22 * 3_600)
            let windowEnd = calendar.startOfDay(for: morning).addingTimeInterval(6 * 3_600)
            let count = samples.filter { $0.0 >= windowStart && $0.0 < windowEnd }.count
            #expect(count >= 2, "night starting \(evening) has \(count) nocturnal heart-rate samples")
        }
    }

    /// The seeded store is sufficient for the existing insights to appear:
    /// a complete baseline with a readiness score and training load, at least
    /// one insight per section, and non-empty chart series.
    @Test
    func seededExampleDataProducesInsights() async throws {
        let service = makeService()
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
        let first = makeService()
        let second = makeService()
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
                debugString(event.startDate), debugString(event.endDate), event.stage,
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
    }

    @Test
    func seededBodyBatteryRisesOvernight() async throws {
        let service = makeService()
        await seed(service)

        let calendar = Calendar.current
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: fixedNow))
        let dayStart = calendar.startOfDay(for: yesterday)
        let morningEnd = dayStart.addingTimeInterval(7 * 3_600)
        let samples = try await service.withModelContext { context in
            try context.fetch(FetchDescriptor<BodyBatterySample>()).map { ($0.timestamp, $0.level) }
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
        let service = makeService()
        DeviceRegistrationStore().lastConnectedDeviceId = nil

        #expect(await service.insertExampleDataForRegisteredDevice(now: fixedNow) == false)
        #expect(try await service.withModelContext { context in
            try context.fetch(FetchDescriptor<Device>()).isEmpty
        })
    }

    @Test
    func insertExampleDataForRegisteredDeviceSeedsRegisteredDevice() async throws {
        let service = makeService()
        let registeredId = UUID()
        DeviceRegistrationStore().lastConnectedDeviceId = registeredId
        defer { DeviceRegistrationStore().lastConnectedDeviceId = nil }

        #expect(await service.insertExampleDataForRegisteredDevice(now: fixedNow) == true)
        let deviceIds = try await service.withModelContext { context in
            try context.fetch(FetchDescriptor<Device>()).map(\.deviceId)
        }
        #expect(deviceIds == [registeredId.uuidString])
    }

    @Test
    func clearAllDataRemovesEveryRow() async throws {
        let service = makeService()
        await seed(service)

        try await withTemporaryLogRecorder { _ in
            try await service.clearAllData()
        }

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
        #expect(try await rowCount(NapEntry.self, in: service) == 0)
        #expect(try await rowCount(SleepDisruptionEntry.self, in: service) == 0)
        #expect(try await rowCount(HrvSummaryEntry.self, in: service) == 0)
        #expect(try await rowCount(WeightEntry.self, in: service) == 0)
        #expect(try await rowCount(BloodPressureEntry.self, in: service) == 0)
    }

    @Test
    func clearAllDataClearsUserDefaultsState() async throws {
        let service = makeService()
        let defaults = UserDefaults.standard
        let store = DeviceRegistrationStore()
        store.lastConnectedDeviceId = UUID()
        await store.markDeviceRegistered()
        defaults.set(true, forKey: DebugLogRecorder.enabledDefaultsKey)
        defer {
            defaults.removeObject(forKey: "lastConnectedDeviceId")
            defaults.removeObject(forKey: "hasRegisteredDevice")
            defaults.removeObject(forKey: DebugLogRecorder.enabledDefaultsKey)
        }

        try await withTemporaryLogRecorder { _ in
            try await service.clearAllData()
        }

        #expect(defaults.object(forKey: "lastConnectedDeviceId") == nil)
        #expect(defaults.object(forKey: "hasRegisteredDevice") == nil)
        #expect(defaults.object(forKey: DebugLogRecorder.enabledDefaultsKey) == nil)
        #expect(DeviceRegistrationStore().lastConnectedDeviceId == nil)
        #expect(!DeviceRegistrationStore().isDeviceRegistered)
    }

    @Test
    func clearAllDataClearsDebugLogFiles() async throws {
        let service = makeService()
        try await withTemporaryLogRecorder { recorder in
            recorder.isEnabled = true
            recorder.record(category: "Test", level: "log", message: "hello")
            await recorder.flushForTesting()
            let logURL = recorder.logFileURL
            #expect(FileManager.default.fileExists(atPath: logURL.path))

            try await service.clearAllData()

            await recorder.flushForTesting()
            #expect(!FileManager.default.fileExists(atPath: logURL.path))
            #expect(!FileManager.default.fileExists(atPath: logURL.appendingPathExtension("1").path))
        }
    }
}
#endif
#endif
