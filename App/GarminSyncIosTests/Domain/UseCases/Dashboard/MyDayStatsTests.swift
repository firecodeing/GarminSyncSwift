import Foundation
import GarminEntities
import Persistence
import SQLiteData
import Testing
@testable import Data
@testable import Domain
@testable import GarminCore

struct MyDayStatsTests {
    // MARK: - Domain: MyDayStats use case

    @Test
    func mapsRepositoryOutputsIntoSnapshot() async {
        let now = Date()
        let session = MyDayStatsSnapshot.SleepSession(
            startDate: now.addingTimeInterval(-28_800),
            endDate: now,
            deepDuration: 3_600,
            lightDuration: 7_200,
            remDuration: 5_400,
            awakeDuration: 600,
            overallScore: 84
        )
        let assessment = MyDayStatsSnapshot.SleepAssessment(
            overallScore: 84,
            deepScore: 70,
            lightScore: 60,
            remScore: 50,
            awakeScore: 40
        )
        let stageEvent = MyDayStatsSnapshot.SleepStageEvent(
            startDate: now.addingTimeInterval(-28_200),
            endDate: now.addingTimeInterval(-24_600),
            stage: "deep"
        )
        let repository = MyDayStatsRepositoryMock()
        repository.lastSyncDateDeviceIdStringDateReturnValue = now
        repository.latestSleepSessionDeviceIdStringMyDayStatsSnapshotSleepSessionReturnValue = session
        repository.latestSleepAssessmentDeviceIdStringMyDayStatsSnapshotSleepAssessmentReturnValue = assessment
        repository.stubSleepStageEvents([stageEvent])
        repository.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = [session]
        repository.bodyBatterySamplesDeviceIdStringSinceDateMyDayStatsSnapshotBodyBatteryPointReturnValue = [
            MyDayStatsSnapshot.BodyBatteryPoint(timestamp: now, level: 78),
        ]
        repository.stressSamplesDeviceIdStringFromDateToDateMyDayStatsSnapshotStressPointReturnValue = [
            MyDayStatsSnapshot.StressPoint(timestamp: now, value: 22),
        ]
        repository.activityMarkersDeviceIdStringFromDateToDateMyDayStatsSnapshotActivityMarkerReturnValue = [
            MyDayStatsSnapshot.ActivityMarker(date: now, title: "Running"),
        ]
        repository.latestHrvSummaryDeviceIdStringMyDayStatsSnapshotHrvSummaryReturnValue = MyDayStatsSnapshot
            .HrvSummary(
                weeklyAverage: 52,
                lastNightAverage: 48,
                baselineLowUpper: 40,
                baselineBalancedLower: 45,
                baselineBalancedUpper: 60
            )
        repository.hrvSamplesDeviceIdStringSinceDateMyDayStatsSnapshotHrvPointReturnValue = [
            MyDayStatsSnapshot.HrvPoint(timestamp: now, value: 48),
        ]
        let useCase = MyDayStats(repository: repository)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.lastSyncDate == now)
        #expect(snapshot.sleep.session == session)
        #expect(snapshot.sleep.assessment == assessment)
        #expect(snapshot.sleep.stageEvents == [stageEvent])
        #expect(snapshot.sleep.recentSessions == [session])
        #expect(snapshot.bodyBattery.currentLevel == 78)
        #expect(snapshot.bodyBattery.samples.count == 1)
        #expect(snapshot.stress.averageScore == 22)
        #expect(snapshot.stress.samples.count == 1)
        #expect(snapshot.stress.markers.count == 1)
        #expect(snapshot.hrv.summary?.lastNightAverage == 48)
        #expect(snapshot.hrv.samples.count == 1)
        let invocations = repository.latestSleepSessionDeviceIdStringMyDayStatsSnapshotSleepSessionReceivedInvocations
        #expect(invocations == ["device-1"])
    }

    @Test
    func requestsStageEventsForTheLatestNight() async {
        let now = Date()
        let session = MyDayStatsSnapshot.SleepSession(
            startDate: now.addingTimeInterval(-28_800),
            endDate: now,
            deepDuration: 3_600,
            lightDuration: 7_200,
            remDuration: 5_400,
            awakeDuration: 600,
            overallScore: 84
        )
        let repository = MyDayStatsRepositoryMock()
        repository.latestSleepSessionDeviceIdStringMyDayStatsSnapshotSleepSessionReturnValue = session
        var queriedSessions: [MyDayStatsSnapshot.SleepSession] = []
        repository.stubSleepStageEvents([], onQuery: { _, session in
            queriedSessions.append(session)
        })
        repository.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = []
        repository.bodyBatterySamplesDeviceIdStringSinceDateMyDayStatsSnapshotBodyBatteryPointReturnValue = []
        repository.stressSamplesDeviceIdStringFromDateToDateMyDayStatsSnapshotStressPointReturnValue = []
        repository.activityMarkersDeviceIdStringFromDateToDateMyDayStatsSnapshotActivityMarkerReturnValue = []
        repository.hrvSamplesDeviceIdStringSinceDateMyDayStatsSnapshotHrvPointReturnValue = []
        let useCase = MyDayStats(repository: repository)

        _ = await useCase.execute(deviceId: "device-1", now: now)

        #expect(repository.sleepStageEventsCallCount == 1)
        #expect(queriedSessions == [session])
    }

    @Test
    func filtersBodyBatteryToStartOfDay() async {
        let now = Date()
        let today = Calendar.current.startOfDay(for: now)
        let repository = makeEmptyRepository()
        let useCase = MyDayStats(repository: repository)

        _ = await useCase.execute(deviceId: "device-1", now: now)

        let invocations = repository
            .bodyBatterySamplesDeviceIdStringSinceDateMyDayStatsSnapshotBodyBatteryPointReceivedInvocations
        #expect(invocations.first?.since == today)
    }

    @Test
    func requestsStressNavigationRange() async {
        let now = Date()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let navigationStart = calendar.date(byAdding: .day, value: -29, to: today) ?? today
        let repository = makeEmptyRepository()
        let useCase = MyDayStats(repository: repository)

        _ = await useCase.execute(deviceId: "device-1", now: now)

        let invocations = repository
            .stressSamplesDeviceIdStringFromDateToDateMyDayStatsSnapshotStressPointReceivedInvocations
        #expect(invocations.first?.from == navigationStart)
        #expect(invocations.first?.to == now)
        let markerInvocations = repository
            .activityMarkersDeviceIdStringFromDateToDateMyDayStatsSnapshotActivityMarkerReceivedInvocations
        #expect(markerInvocations.first?.from == navigationStart)
        #expect(markerInvocations.first?.to == now)
    }

    @Test
    func requestsSleepHistoryForSixMonths() async {
        let now = Date()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let historyStart = calendar.date(byAdding: .month, value: -6, to: today) ?? today
        let repository = makeEmptyRepository()
        let useCase = MyDayStats(repository: repository)

        _ = await useCase.execute(deviceId: "device-1", now: now)

        let invocations = repository
            .recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReceivedInvocations
        #expect(invocations.first?.since == historyStart)
    }

    @Test
    func averagesOnlyTodaysStressSamples() async {
        let now = Date()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let repository = makeEmptyRepository()
        repository.stressSamplesDeviceIdStringFromDateToDateMyDayStatsSnapshotStressPointReturnValue = [
            MyDayStatsSnapshot.StressPoint(timestamp: yesterday.addingTimeInterval(3_600), value: 90),
            MyDayStatsSnapshot.StressPoint(timestamp: today.addingTimeInterval(3_600), value: 20),
            MyDayStatsSnapshot.StressPoint(timestamp: today.addingTimeInterval(7_200), value: 40),
        ]
        let useCase = MyDayStats(repository: repository)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        // Only the two samples of today feed the average; the navigation
        // range keeps all samples for the date navigation.
        #expect(snapshot.stress.averageScore == 30)
        #expect(snapshot.stress.samples.count == 3)
    }

    @Test
    func emptyRepositoryProducesEmptySnapshot() async {
        let repository = makeEmptyRepository()
        let useCase = MyDayStats(repository: repository)

        let snapshot = await useCase.execute(deviceId: "device-1", now: Date())

        #expect(snapshot == MyDayStatsSnapshot())
        #expect(snapshot.sleep.session == nil)
        #expect(snapshot.sleep.stageEvents.isEmpty)
        #expect(snapshot.bodyBattery.currentLevel == nil)
        #expect(snapshot.stress.averageScore == nil)
        #expect(snapshot.hrv.summary == nil)
        // No session means no stage-event query and no fabricated values.
        #expect(repository.sleepStageEventsCallCount == 0)
    }

    @Test
    func sleepRegularityIsPopulatedFromLoadedSessions() async throws {
        let now = Date()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        // Twelve sessions on twelve distinct nights within the
        // trailing 14-day window, alternating 22:00 (1320 min) and
        // 01:00 (60 min) start times: population std dev 630 min.
        let sessions = (0..<12).map { index -> MyDayStatsSnapshot.SleepSession in
            let night = calendar.date(byAdding: .day, value: -index, to: today) ?? today
            let offset = index % 2 == 0 ? 22.0 * 3_600 : 3_600
            return MyDayStatsSnapshot.SleepSession(
                startDate: night.addingTimeInterval(offset),
                endDate: nil,
                deepDuration: 3_600,
                lightDuration: 7_200,
                remDuration: 5_400,
                awakeDuration: 600,
                overallScore: nil
            )
        }
        let repository = makeEmptyRepository()
        repository.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = sessions
        let useCase = MyDayStats(repository: repository)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        let regularity = try #require(snapshot.sleep.sleepRegularity)
        #expect(regularity.nightCount == 12)
        #expect(abs(regularity.startTimeStdDevMinutes - 630) < 0.001)
    }

    @Test
    func sleepRegularityIsNilBelowRequiredNightCount() async {
        let now = Date()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        // Five nights is below the ten-night requirement.
        let sessions = (0..<5).map { index -> MyDayStatsSnapshot.SleepSession in
            let night = calendar.date(byAdding: .day, value: -index, to: today) ?? today
            return MyDayStatsSnapshot.SleepSession(
                startDate: night.addingTimeInterval(22.0 * 3_600),
                endDate: nil,
                deepDuration: 3_600,
                lightDuration: 7_200,
                remDuration: 5_400,
                awakeDuration: 600,
                overallScore: nil
            )
        }
        let repository = makeEmptyRepository()
        repository.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = sessions
        let useCase = MyDayStats(repository: repository)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.sleep.sleepRegularity == nil)
    }

    @Test
    func sleepRegularityIsNilWhenStartTimesTooRegular() async {
        let now = Date()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        // Twelve nights, but every start time is 22:00: the spread
        // is below the 90-minute requirement.
        let sessions = (0..<12).map { index -> MyDayStatsSnapshot.SleepSession in
            let night = calendar.date(byAdding: .day, value: -index, to: today) ?? today
            return MyDayStatsSnapshot.SleepSession(
                startDate: night.addingTimeInterval(22.0 * 3_600),
                endDate: nil,
                deepDuration: 3_600,
                lightDuration: 7_200,
                remDuration: 5_400,
                awakeDuration: 600,
                overallScore: nil
            )
        }
        let repository = makeEmptyRepository()
        repository.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = sessions
        let useCase = MyDayStats(repository: repository)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.sleep.sleepRegularity == nil)
    }

    /// A repository mock with every fetch returning nil or empty.
    private func makeEmptyRepository() -> MyDayStatsRepositoryMock {
        let repository = MyDayStatsRepositoryMock()
        repository.lastSyncDateDeviceIdStringDateReturnValue = nil
        repository.latestSleepSessionDeviceIdStringMyDayStatsSnapshotSleepSessionReturnValue = nil
        repository.latestSleepAssessmentDeviceIdStringMyDayStatsSnapshotSleepAssessmentReturnValue = nil
        repository.stubSleepStageEvents([])
        repository.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = []
        repository.bodyBatterySamplesDeviceIdStringSinceDateMyDayStatsSnapshotBodyBatteryPointReturnValue = []
        repository.stressSamplesDeviceIdStringFromDateToDateMyDayStatsSnapshotStressPointReturnValue = []
        repository.activityMarkersDeviceIdStringFromDateToDateMyDayStatsSnapshotActivityMarkerReturnValue = []
        repository.latestHrvSummaryDeviceIdStringMyDayStatsSnapshotHrvSummaryReturnValue = nil
        repository.hrvSamplesDeviceIdStringSinceDateMyDayStatsSnapshotHrvPointReturnValue = []
        return repository
    }

    // MARK: - Data layer (owning test files constraint): persistSleep stores
    // each FIT stage event as a SleepStageEvent while keeping the SleepSession
    // duration aggregation unchanged.

    @Test
    func persistSleepStoresEachStageEvent() async throws {
        let service = try SyncPersistenceService(database: PersistenceDatabase.makeQueue())
        try await service.persist(sleepResult(), deviceId: "device-1", deviceName: "Test Watch")

        let events = try await service.withDatabase { db in
            let deviceIds = Dictionary(
                uniqueKeysWithValues: (try Device.all.fetchAll(db)).map { ($0.id, $0.deviceId) }
            )
            return try SleepStageEvent.all.fetchAll(db).map {
                (stage: $0.stage.rawValue, deviceId: $0.deviceID.flatMap { deviceIds[$0] })
            }
        }
        #expect(events.count == 2)
        #expect(events.map(\.stage).sorted() == ["deep", "light"])
        #expect(events.allSatisfy { $0.deviceId == "device-1" })

        // The SleepSession duration aggregation is unchanged.
        let sessions = try await service.withDatabase { db in
            try SleepSession.all.fetchAll(db).map {
                (
                    deepDuration: $0.deepDuration,
                    lightDuration: $0.lightDuration,
                    remDuration: $0.remDuration,
                    awakeDuration: $0.awakeDuration
                )
            }
        }
        #expect(sessions.count == 1)
        let session = try #require(sessions.first)
        #expect(session.deepDuration == 13_800)
        #expect(session.lightDuration == 7_200)
        #expect(session.remDuration == 0)
        #expect(session.awakeDuration == 0)
    }

    @Test
    func repersistDoesNotDuplicateStageEvents() async throws {
        let service = try SyncPersistenceService(database: PersistenceDatabase.makeQueue())
        try await service.persist(sleepResult(), deviceId: "device-1", deviceName: "Test Watch")
        try await service.persist(sleepResult(), deviceId: "device-1", deviceName: "Test Watch")

        let counts = try await service.withDatabase { db -> [String: Int] in
            var result: [String: Int] = [:]
            result["SleepStageEvent"] = try SleepStageEvent.all.fetchAll(db).count
            result["SleepSession"] = try SleepSession.all.fetchAll(db).count
            return result
        }
        #expect(counts["SleepStageEvent"] == 2)
        #expect(counts["SleepSession"] == 1)
    }

    private func sleepResult() -> FitParseResult {
        let start = Date(timeIntervalSince1970: 3_000_000)
        return .sleep(FitSleepData(
            session: FitSleepSession(
                inBedStartDate: start,
                inBedEndDate: start.addingTimeInterval(28_800),
                events: [
                    FitSleepEvent(
                        startDate: start.addingTimeInterval(600),
                        endDate: start.addingTimeInterval(14_400),
                        stage: .deep
                    ),
                    FitSleepEvent(
                        startDate: start.addingTimeInterval(14_400),
                        endDate: start.addingTimeInterval(21_600),
                        stage: .light
                    ),
                ]
            ),
            assessments: [FitSleepAssessment(
                date: start,
                overallScore: 80,
                deepScore: 70,
                lightScore: 60,
                remScore: 50,
                awakeScore: 40,
                durationScore: 90,
                qualityScore: 85,
                recoveryScore: 75
            )],
            disruptions: []
        ))
    }
}

extension MyDayStatsRepositoryMock {
    /// How many times the sleep-stage-events query was called.
    fileprivate var sleepStageEventsCallCount: Int {
        sleepStageEventsDeviceIdStringSessionMyDayStatsSnapshotSleepSessionMyDayStatsSnapshotSleepStageEventCallsCount
    }

    /// Stubs the sleep-stage-events query to return `events`, reporting each
    /// query through `onQuery` when provided.
    fileprivate func stubSleepStageEvents(
        _ events: [MyDayStatsSnapshot.SleepStageEvent],
        onQuery: ((String, MyDayStatsSnapshot.SleepSession) -> Void)? = nil
    ) {
        sleepStageEventsDeviceIdStringSessionMyDayStatsSnapshotSleepSessionMyDayStatsSnapshotSleepStageEventClosure =
            { deviceId, session in
                onQuery?(deviceId, session)
                return events
            }
    }
}
