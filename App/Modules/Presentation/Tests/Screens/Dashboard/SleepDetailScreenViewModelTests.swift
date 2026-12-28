import Foundation
import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct SleepDetailScreenViewModelTests {
    @Test
    func averageAsleepExcludesAwakeTime() async {
        let (sut, _, _, _) = await makeViewModel()
        let session = makeSession(startDate: Date(), endDate: nil, deep: 3_600, light: 7_200, rem: 5_400, awake: 600)

        #expect(sut.averageAsleep(sessions: [session]) == 3_600 + 7_200 + 5_400)
    }

    // MARK: - Day loading and navigation (AC-D3/AC-D11)

    @Test
    func loadDayLoadsTheSelectedNightsSessionAndStageEvents() async {
        let (sut, _, useCase, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let nightStart = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let night = makeSession(
            startDate: nightStart,
            endDate: today.addingTimeInterval(6 * 3_600),
            deep: 3_600,
            light: 7_200,
            rem: 5_400,
            awake: 600
        )
        useCase.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = [night]
        useCase.latestSleepAssessmentDeviceIdStringMyDayStatsSnapshotSleepAssessmentReturnValue =
            MyDayStatsSnapshot.SleepAssessment(
                overallScore: 84,
                deepScore: nil,
                lightScore: nil,
                remScore: nil,
                awakeScore: nil
            )
        useCase
            // swiftlint:disable:next line_length generated mock identifier
            .sleepStageEventsDeviceIdStringSessionMyDayStatsSnapshotSleepSessionMyDayStatsSnapshotSleepStageEventReturnValue =
            [
                makeStageEvent(startDate: nightStart, endDate: nightStart.addingTimeInterval(3_600), stage: "deep"),
            ]

        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load()

        #expect(sut.nightSession == night)
        #expect(sut.nightStageEvents.count == 1)
        #expect(sut.recentSessions == [night])
        #expect(sut.sleepAssessment?.overallScore == 84)
        #expect(sut.scoreValue == "84")
    }

    @Test
    func loadLoadsTheWeekAggregationTogetherWithTheNight() async {
        let (sut, graphSeriesUseCase, _, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        let weekSessions = [
            makeSession(startDate: Date(), endDate: nil, deep: 3_600, light: 7_200, rem: 5_400, awake: 600),
        ]
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            GraphSeriesSnapshot(metric: .sleep, range: .week, sleepSessions: weekSessions)

        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load()

        // The permanent "This week" card loads together with the night.
        let requests = graphSeriesUseCase
            // swiftlint:disable:next line_length generated mock identifier
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        #expect(requests.count == 1)
        #expect(requests[0].metric == .sleep)
        #expect(requests[0].range == .week)
        #expect(sut.weekSessions == weekSessions)
    }

    @Test
    func loadForSelectsTheNightsSessionOfTheNavigatedDate() async {
        let (sut, _, useCase, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        // The night of two days ago: started the evening before, spans
        // its midnight.
        let nightDay = calendar.date(byAdding: .day, value: -2, to: today) ?? today
        let nightStart = calendar.date(byAdding: .day, value: -1, to: nightDay) ?? nightDay
        let navigatedNight = makeSession(
            startDate: nightStart,
            endDate: nightDay.addingTimeInterval(6 * 3_600),
            deep: 3_600,
            light: 7_200,
            rem: 5_400,
            awake: 600
        )
        // A different night must not be picked.
        let otherNight = makeSession(
            startDate: calendar.date(byAdding: .day, value: -4, to: today) ?? today,
            endDate: calendar.date(byAdding: .day, value: -3, to: today) ?? today,
            deep: 1_800,
            light: 3_600,
            rem: 2_700,
            awake: 300
        )
        useCase.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = [
            otherNight,
            navigatedNight,
        ]
        useCase
            // swiftlint:disable:next line_length generated mock identifier
            .sleepStageEventsDeviceIdStringSessionMyDayStatsSnapshotSleepSessionMyDayStatsSnapshotSleepStageEventReturnValue =
            []

        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load(for: nightDay)

        #expect(sut.selectedDate == nightDay)
        #expect(sut.nightSession == navigatedNight)
    }

    @Test
    func loadForClampsAtToday() async {
        let (sut, _, _, dataDeviceIdSubject) = await makeViewModel()
        dataDeviceIdSubject.yield(UUID().uuidString)
        #expect(await waitUntil { sut.dataDeviceId != nil })
        let future = Date().addingTimeInterval(3 * 24 * 3_600)

        await sut.load(for: future)

        #expect(Calendar.current.isDate(sut.selectedDate, inSameDayAs: Date()))
        #expect(sut.canGoNext == false)
    }

    @Test
    func loadForClampsAtTheWindowStart() async {
        let (sut, _, _, dataDeviceIdSubject) = await makeViewModel()
        dataDeviceIdSubject.yield(UUID().uuidString)
        #expect(await waitUntil { sut.dataDeviceId != nil })
        let longAgo = Date().addingTimeInterval(-400 * 24 * 3_600)

        await sut.load(for: longAgo)

        #expect(sut.selectedDate == sut.navigationWindowStart)
        #expect(sut.canGoPrevious == false)
    }

    @Test
    func navigatedDayWithoutSessionRendersTheEmptyState() async {
        let (sut, _, useCase, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        // A session from a different night only — nothing spans the
        // selected day's midnight.
        useCase.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = [
            makeSession(
                startDate: calendar.date(byAdding: .day, value: -10, to: today) ?? today,
                endDate: calendar.date(byAdding: .day, value: -9, to: today) ?? today,
                deep: 3_600,
                light: 7_200,
                rem: 5_400,
                awake: 600
            ),
        ]

        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load(for: today)

        #expect(sut.nightSession == nil)
        #expect(sut.nightStageEvents.isEmpty)
        #expect(sut.asleepValue == "—")
        #expect(sut.scoreValue == "—")
        #expect(sut.stripSegments.isEmpty)
        #expect(sut.sleepInsight == nil)
    }

    @Test
    func heroLabelShowsLastNightTodayAndTheFullDateWhenNavigated() {
        let sut = makeViewModelForDerivedValues()
        // Today → "Last night"; a navigated date → the full `dayTitle`
        // (the HTML `renderSleep` behavior, e.g. "Tuesday, June 10").
        sut.selectedDate = Date()
        #expect(sut.heroLabel == "Last night")

        let calendar = Calendar.current
        let navigated = calendar.date(byAdding: .day, value: -2, to: Date()) ?? Date()
        sut.selectedDate = navigated
        #expect(sut.heroLabel == DateFormatters.dayTitle(navigated))
    }

    @Test
    func asleepValuePartsSplitHoursAndMinutes() {
        let sut = makeViewModelForDerivedValues()
        sut.nightSession = makeSession(
            startDate: Date(),
            endDate: nil,
            deep: 3_600,
            light: 14_400,
            rem: 10_800,
            awake: 600
        )
        // 8 h asleep → [("8", "h"), ("00", "m")]; no session → nil.
        let parts = sut.asleepValueParts
        #expect(parts?.count == 2)
        #expect(parts?[0].value == "8")
        #expect(parts?[0].unit == "h")
        #expect(parts?[1].value == "00")
        #expect(parts?[1].unit == "m")

        sut.nightSession = nil
        #expect(sut.asleepValueParts == nil)
    }

    @Test
    func vsAverageValueShowsTheSignedDelta() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        // The selected night: 8 h asleep. The other nights average
        // 7 h 30 m → +30 min.
        let night = makeSession(startDate: start, endDate: nil, deep: 3_600, light: 14_400, rem: 10_800, awake: 600)
        sut.nightSession = night
        sut.recentSessions = [
            night,
            makeSession(
                startDate: start.addingTimeInterval(-86_400),
                endDate: nil,
                deep: 3_600,
                light: 13_500,
                rem: 9_900,
                awake: 600
            ),
            makeSession(
                startDate: start.addingTimeInterval(-172_800),
                endDate: nil,
                deep: 3_600,
                light: 13_500,
                rem: 9_900,
                awake: 600
            ),
        ]

        #expect(sut.vsAverageValue == "+30 min")
    }

    @Test
    func vsAverageValueIsNegativeWhenBelowAverage() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        let night = makeSession(startDate: start, endDate: nil, deep: 1_800, light: 7_200, rem: 5_400, awake: 600)
        sut.nightSession = night
        sut.recentSessions = [
            night,
            makeSession(
                startDate: start.addingTimeInterval(-86_400),
                endDate: nil,
                deep: 3_600,
                light: 14_400,
                rem: 10_800,
                awake: 600
            ),
        ]

        // Night asleep 14,400 s vs the other night's 28,800 s
        // → −14,400 s = −240 min.
        #expect(sut.vsAverageValue == "-240 min")
    }

    @Test
    func vsAverageValueIsNilWithoutHistory() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        let night = makeSession(startDate: start, endDate: nil, deep: 3_600, light: 7_200, rem: 5_400, awake: 600)
        sut.nightSession = night
        sut.recentSessions = [night]

        #expect(sut.vsAverageValue == nil)
    }

    @Test
    func bedtimeVariationValueFollowsTheRegularityComputation() async {
        let (sut, _, useCase, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        // Twelve nights alternating 22:00 and 01:00 starts: population
        // std dev 630 minutes, above the 90-minute requirement.
        let sessions = (0..<12).map { index -> MyDayStatsSnapshot.SleepSession in
            let night = calendar.date(byAdding: .day, value: -index, to: today) ?? today
            let offset = index % 2 == 0 ? 22.0 * 3_600 : 3_600
            return makeSession(
                startDate: night.addingTimeInterval(offset),
                endDate: nil,
                deep: 3_600,
                light: 7_200,
                rem: 5_400,
                awake: 600
            )
        }
        useCase.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = sessions

        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load()

        #expect(sut.sleepRegularity != nil)
        #expect(sut.bedtimeVariationValue == "±630 min")
    }

    @Test
    func bedtimeVariationValueIsEmDashBelowTheNightRequirement() async {
        let (sut, _, useCase, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        // Five nights is below the ten-night requirement.
        useCase.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = (0..<5)
            .map { index in
                let night = calendar.date(byAdding: .day, value: -index, to: today) ?? today
                return makeSession(
                    startDate: night.addingTimeInterval(22.0 * 3_600),
                    endDate: nil,
                    deep: 3_600,
                    light: 7_200,
                    rem: 5_400,
                    awake: 600
                )
            }

        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load()

        #expect(sut.sleepRegularity == nil)
        #expect(sut.bedtimeVariationValue == "—")
    }

    @Test
    func stageDistributionSumsDurationsAndShares() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        sut.nightStageEvents = [
            makeStageEvent(startDate: start, endDate: start.addingTimeInterval(3_600), stage: "deep"),
            makeStageEvent(
                startDate: start.addingTimeInterval(3_600),
                endDate: start.addingTimeInterval(10_800),
                stage: "light"
            ),
            makeStageEvent(
                startDate: start.addingTimeInterval(10_800),
                endDate: start.addingTimeInterval(14_400),
                stage: "rem"
            ),
            makeStageEvent(
                startDate: start.addingTimeInterval(14_400),
                endDate: start.addingTimeInterval(15_000),
                stage: "awake"
            ),
            makeStageEvent(
                startDate: start.addingTimeInterval(15_000),
                endDate: start.addingTimeInterval(15_600),
                stage: "unknown"
            ),
        ]

        let distribution = sut.stageDistribution

        #expect(distribution.map(\.stage) == [.deep, .light, .rem, .awake])
        #expect(distribution[0].duration == 3_600)
        #expect(distribution[1].duration == 7_200)
        #expect(distribution[2].duration == 3_600)
        #expect(distribution[3].duration == 600)
        // Shares of the 15,000 s known-stage total.
        #expect(distribution[0].share == 3_600.0 / 15_000.0)
        #expect(distribution[1].share == 7_200.0 / 15_000.0)
        let shareSum = distribution.reduce(0.0) { $0 + $1.share }
        #expect(abs(shareSum - 1) < 0.0001)
    }

    @Test
    func distributionDurationTextFormatsPositiveDurationsAndEmDashesZero() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        sut.nightStageEvents = [
            makeStageEvent(startDate: start, endDate: start.addingTimeInterval(3_600), stage: "deep"),
        ]

        let rows = sut.stageDistribution

        // A stage that occurred renders its detailed duration; a stage
        // with no events renders the em dash, never a fabricated zero.
        #expect(rows.first { $0.stage == .deep }?.durationText == DurationFormatters.detailed(3_600))
        #expect(rows.first { $0.stage == .light }?.durationText == "—")
    }

    @Test
    func weekAverageDerivationsAreNilWithoutSessions() async {
        let (sut, _, _, _) = await makeViewModel()

        #expect(sut.weekSessions.isEmpty)
        #expect(sut.weekAverageAsleep == nil)
        #expect(sut.weekAverageValueParts == nil)
        #expect(sut.weekCardTakeaway == nil)
    }

    @Test
    func stripCaptionShowsStageAndTimeRange() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        let end = start.addingTimeInterval(1_800)
        let segment = SleepStageStripView.Segment(
            stage: .rem,
            start: start,
            end: end
        )

        // The HTML `stageTimeline` caption: stage, time range and duration.
        #expect(
            sut.stripCaption(for: segment)
                == "REM · \(DateFormatters.timeOfDay(start)) – \(DateFormatters.timeOfDay(end)) · 30 min"
        )
    }

    @Test
    func weekTakeawayNamesTheWeakestNightBelowAverage() async throws {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        let calendar = Calendar.current
        let sessions = [
            makeSession(startDate: start, endDate: nil, deep: 3_600, light: 14_400, rem: 10_800, awake: 600),
            makeSession(
                startDate: start.addingTimeInterval(-86_400),
                endDate: nil,
                deep: 3_600,
                light: 14_400,
                rem: 10_800,
                awake: 600
            ),
            // Weakest night: 4 h asleep — 4 h below the 8 h average.
            makeSession(
                startDate: calendar.date(byAdding: .day, value: -2, to: start) ?? start,
                endDate: nil,
                deep: 1_800,
                light: 7_200,
                rem: 3_600,
                awake: 600
            ),
        ]

        let takeaway = try #require(sut.weekTakeaway(sessions: sessions))
        #expect(takeaway.contains("min below your average"))
        #expect(takeaway.contains("180"))
    }

    @Test
    func weekTakeawayIsNilWhenNightsAreEven() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        let sessions = (0..<3).map { index in
            makeSession(
                startDate: start.addingTimeInterval(-Double(index) * 86_400),
                endDate: nil,
                deep: 3_600,
                light: 14_400,
                rem: 10_800,
                awake: 600
            )
        }

        #expect(sut.weekTakeaway(sessions: sessions) == nil)
        #expect(sut.weekTakeaway(sessions: []) == nil)
    }

    @Test
    func sleepInsightFollowsTheDeepEarlyRemLatePattern() async {
        let (sut, _, _, _) = await makeViewModel()
        let nightStart = Date(timeIntervalSince1970: 1_772_000_000)
        let hour = 3_600.0
        // Deep sleep in the first half, REM in the second half of an
        // 8-hour night.
        sut.nightStageEvents = [
            makeStageEvent(startDate: nightStart, endDate: nightStart.addingTimeInterval(2 * hour), stage: "deep"),
            makeStageEvent(
                startDate: nightStart.addingTimeInterval(2 * hour),
                endDate: nightStart.addingTimeInterval(5 * hour),
                stage: "light"
            ),
            makeStageEvent(
                startDate: nightStart.addingTimeInterval(5 * hour),
                endDate: nightStart.addingTimeInterval(8 * hour),
                stage: "rem"
            ),
        ]

        #expect(sut.sleepInsight != nil)
        #expect(sut.sleepInsight?.contains("Deep sleep came early") == true)
    }

    @Test
    func sleepInsightIsNilWhenThePatternDoesNotHold() async {
        let (sut, _, _, _) = await makeViewModel()
        let nightStart = Date(timeIntervalSince1970: 1_772_000_000)
        let hour = 3_600.0
        // REM early, deep late — the pattern does not hold.
        sut.nightStageEvents = [
            makeStageEvent(startDate: nightStart, endDate: nightStart.addingTimeInterval(2 * hour), stage: "rem"),
            makeStageEvent(
                startDate: nightStart.addingTimeInterval(2 * hour),
                endDate: nightStart.addingTimeInterval(5 * hour),
                stage: "light"
            ),
            makeStageEvent(
                startDate: nightStart.addingTimeInterval(5 * hour),
                endDate: nightStart.addingTimeInterval(8 * hour),
                stage: "deep"
            ),
        ]

        #expect(sut.sleepInsight == nil)
    }

    @Test
    func scoreBadgeFollowsTheNightScore() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()

        func session(score: Int?) -> MyDayStatsSnapshot.SleepSession {
            MyDayStatsSnapshot.SleepSession(
                startDate: start,
                endDate: nil,
                deepDuration: 3_600,
                lightDuration: 7_200,
                remDuration: 5_400,
                awakeDuration: 600,
                overallScore: score
            )
        }

        // The badge text carries the score plus its band word (the HTML
        // "84 good" pill grammar), tinted by the band.
        sut.nightSession = session(score: 85)
        #expect(sut.scoreBadge?.text == "85 good")
        #expect(sut.scoreBadge?.tint == .good)

        sut.nightSession = session(score: 70)
        #expect(sut.scoreBadge?.text == "70 fair")
        #expect(sut.scoreBadge?.tint == .info)

        sut.nightSession = session(score: 50)
        #expect(sut.scoreBadge?.text == "50 poor")
        #expect(sut.scoreBadge?.tint == .warn)

        sut.nightSession = nil
        sut.sleepAssessment = nil
        #expect(sut.scoreBadge == nil)
    }

    @Test
    func loadWithoutDataDeviceClearsEverything() async {
        let (sut, _, _, _) = await makeViewModel()
        sut.series = GraphSeriesSnapshot(metric: .sleep, range: .day)
        sut.nightSession = makeSession(startDate: Date(), endDate: nil, deep: 1, light: 1, rem: 1, awake: 1)
        sut.nightStageEvents = [makeStageEvent(
            startDate: Date(),
            endDate: Date().addingTimeInterval(60),
            stage: "deep"
        )]

        await sut.load()

        #expect(sut.series == nil)
        #expect(sut.nightSession == nil)
        #expect(sut.nightStageEvents.isEmpty)
        #expect(sut.recentSessions.isEmpty)
        #expect(sut.sleepRegularity == nil)
    }

    /// A view model with no device wiring, for the pure derived-value
    /// tests (no async stream subscription to await).
    private func makeViewModelForDerivedValues() -> SleepDetailScreenViewModel {
        let stateUseCase = DashboardStateUseCaseProtocolMock()
        stateUseCase.executeDashboardStateSnapshotReturnValue = DashboardStateSnapshot(
            connectionState: AsyncStream { _ in },
            connectedDevice: AsyncStream { _ in },
            bluetoothState: AsyncStream { _ in },
            dataDeviceId: AsyncStream { _ in },
            error: AsyncStream { _ in },
            syncState: AsyncStream { _ in },
            discoveredFiles: AsyncStream { _ in },
            downloadProgress: AsyncStream { _ in },
            batteryLevel: AsyncStream { _ in },
            lastSyncDate: AsyncStream { _ in }
        )
        let useCase = SleepDetailUseCaseProtocolMock()
        wireRealSleepRules(into: useCase)
        return SleepDetailScreenViewModel(
            stateUseCase: stateUseCase,
            graphSeriesUseCase: GraphSeriesUseCaseProtocolMock(),
            sleepDetailUseCase: useCase
        )
    }

    /// Wires the mock's pure rules (night selection, regularity) to the
    /// real use case so the view model tests exercise the actual domain
    /// rules instead of stubbed nil values.
    private func wireRealSleepRules(into useCase: SleepDetailUseCaseProtocolMock) {
        let realUseCase = SleepDetailUseCase(repository: MyDayStatsRepositoryMock())
        useCase
            .selectNightAtDayDateInSessionsMyDayStatsSnapshotSleepSessionMyDayStatsSnapshotSleepSessionClosure = {
                day, sessions in
                realUseCase.selectNight(at: day, in: sessions)
            }
        useCase
            .sleepRegularitySessionStartDatesDateCalendarCalendarTodayDateSleepRegularityResultClosure = {
                dates, calendar, today in
                realUseCase.sleepRegularity(sessionStartDates: dates, calendar: calendar, today: today)
            }
    }

    private func makeStageEvent(
        startDate: Date,
        endDate: Date,
        stage: String
    ) -> MyDayStatsSnapshot.SleepStageEvent {
        MyDayStatsSnapshot.SleepStageEvent(startDate: startDate, endDate: endDate, stage: stage)
    }

    private func makeSession(
        startDate: Date,
        endDate: Date?,
        deep: TimeInterval,
        light: TimeInterval,
        rem: TimeInterval,
        awake: TimeInterval
    ) -> MyDayStatsSnapshot.SleepSession {
        MyDayStatsSnapshot.SleepSession(
            startDate: startDate,
            endDate: endDate,
            deepDuration: deep,
            lightDuration: light,
            remDuration: rem,
            awakeDuration: awake,
            overallScore: nil
        )
    }

    private func makeViewModel() async -> (
        SleepDetailScreenViewModel,
        GraphSeriesUseCaseProtocolMock,
        SleepDetailUseCaseProtocolMock,
        TestStreamSource<String?>
    ) {
        let dataDeviceIdSubject = TestStreamSource<String?>()
        let stateUseCase = DashboardStateUseCaseProtocolMock()
        stateUseCase.executeDashboardStateSnapshotReturnValue = DashboardStateSnapshot(
            connectionState: AsyncStream { _ in },
            connectedDevice: AsyncStream { _ in },
            bluetoothState: AsyncStream { _ in },
            dataDeviceId: dataDeviceIdSubject.stream,
            error: AsyncStream { _ in },
            syncState: AsyncStream { _ in },
            discoveredFiles: AsyncStream { _ in },
            downloadProgress: AsyncStream { _ in },
            batteryLevel: AsyncStream { _ in },
            lastSyncDate: AsyncStream { _ in }
        )
        let graphSeriesUseCase = GraphSeriesUseCaseProtocolMock()
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            GraphSeriesSnapshot(metric: .sleep, range: .day)
        let useCase = SleepDetailUseCaseProtocolMock()
        wireRealSleepRules(into: useCase)
        useCase.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = []
        useCase.latestSleepAssessmentDeviceIdStringMyDayStatsSnapshotSleepAssessmentReturnValue = nil
        useCase
            // swiftlint:disable:next line_length generated mock identifier
            .sleepStageEventsDeviceIdStringSessionMyDayStatsSnapshotSleepSessionMyDayStatsSnapshotSleepStageEventReturnValue =
            []
        let sut = SleepDetailScreenViewModel(
            stateUseCase: stateUseCase,
            graphSeriesUseCase: graphSeriesUseCase,
            sleepDetailUseCase: useCase
        )
        #expect(await dataDeviceIdSubject.waitForSubscription())
        return (sut, graphSeriesUseCase, useCase, dataDeviceIdSubject)
    }
}
