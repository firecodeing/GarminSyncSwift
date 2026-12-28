import Foundation
import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct InsightsScreenViewModelTests {
    @Test
    func loadPopulatesSnapshotForDataDeviceWithoutConnection() async {
        let (sut, useCase, dataDeviceIdSource) = await makeViewModel()
        let deviceId = UUID().uuidString
        let snapshot = makeSnapshot()
        useCase.executeDeviceIdStringNowDateInsightsSnapshotReturnValue = snapshot

        // No device is ever connected: the fallback data device id drives
        // the load and populates the persisted insights.
        dataDeviceIdSource.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        sut.load()
        #expect(await waitUntil { sut.snapshot != nil })

        #expect(sut.snapshot == snapshot)
        #expect(sut.isLoading == false)
        let calls = useCase.executeDeviceIdStringNowDateInsightsSnapshotReceivedInvocations
        #expect(calls.map { $0.deviceId } == [deviceId])
    }

    @Test
    func snapshotClearedWhenDataDeviceIdBecomesNil() async {
        let (sut, useCase, dataDeviceIdSource) = await makeViewModel()
        let deviceId = UUID().uuidString
        useCase.executeDeviceIdStringNowDateInsightsSnapshotReturnValue = makeSnapshot()

        dataDeviceIdSource.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        sut.load()
        #expect(await waitUntil { sut.snapshot != nil })

        // The data device is forgotten: the snapshot clears.
        dataDeviceIdSource.yield(nil)

        #expect(await waitUntil { sut.snapshot == nil && sut.dataDeviceId == nil })
    }

    @Test
    func loadWithoutDataDeviceClearsSnapshot() async {
        let (sut, useCase, _) = await makeViewModel()

        sut.load()

        #expect(sut.snapshot == nil)
        #expect(sut.isLoading == false)
        #expect(useCase.executeDeviceIdStringNowDateInsightsSnapshotCallsCount == 0)
    }

    @Test
    func loadIsOnDemandOnly() async {
        let (sut, useCase, dataDeviceIdSource) = await makeViewModel()
        let deviceId = UUID().uuidString

        // Knowing a data device does not trigger a load by itself (D3).
        dataDeviceIdSource.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })

        #expect(useCase.executeDeviceIdStringNowDateInsightsSnapshotCallsCount == 0)
        #expect(sut.snapshot == nil)
        #expect(sut.dataDeviceId == deviceId)
    }

    @Test
    func baselineProgressTextFormatsDays() async {
        let (sut, _, _) = await makeViewModel()

        #expect(sut.baselineProgressText(days: 20, target: 14) == "20 of 14 days")
    }

    @Test
    func insightRowValuesFormatResults() async {
        let (sut, _, _) = await makeViewModel()

        #expect(
            sut.trainingLoadValue(
                for: TrainingLoadResult(acwr: 1.234, acuteLoad: 100, chronicLoad: 80, band: .sustainable)
            ) == "ACWR 1.23"
        )
        #expect(
            sut.deepSleepDebtValue(
                for: DeepSleepDebtResult(averageDeepMinutes: 100, baselineDeepMinutes: 145, deficitMinutes: 45)
            ) == "45 min deficit"
        )
        #expect(
            sut.sleepPerformanceValue(for: SleepPerformanceResult(pearson: 0.4237, pairCount: 20)) == "r = 0.42"
        )
        #expect(
            sut.remTrendValue(
                for: RemTrendResult(lastRemPercent: 22.6, baselineRemPercent: 25, dropPoints: 2.4)
            ) == "22% REM"
        )
        #expect(
            sut.sleepRegularityValue(
                for: SleepRegularityResult(startTimeStdDevMinutes: 35.7, nightCount: 20)
            ) == "35 min variation"
        )
        #expect(
            sut.intensityValue(
                for: IntensityResult(vigorousPercent: 18.9, totalModerateMinutes: 100, totalVigorousMinutes: 20)
            ) == "18% vigorous"
        )
        #expect(
            sut.recoveryGapValue(for: RecoveryGapResult(suppressedNights: 3, baselineHrv: 45)) == "3 suppressed nights"
        )
        #expect(
            sut.consistencyValue(for: ConsistencyResult(stepsCV: 0.314, vigorousCV: 0.423)) == "CV 0.31 / 0.42"
        )
        #expect(
            sut.weeklyStructureValue(
                for: WeeklyStructureResult(
                    trainingDays: 4, restDays: 3, longestDayWorkload: 90, medianDayWorkload: 60, suggestions: []
                )
            ) == "4 training days"
        )
    }

    @Test
    func weeklySuggestionsTextJoinsLabels() async {
        let (sut, _, _) = await makeViewModel()
        let result = WeeklyStructureResult(
            trainingDays: 7,
            restDays: 0,
            longestDayWorkload: 120,
            medianDayWorkload: 60,
            suggestions: [.noRestDay, .tooManyTrainingDays]
        )

        #expect(sut.weeklySuggestionsText(for: result) == "No rest day, 6+ training days")
    }

    @Test
    func sectionPresenceFollowsSnapshotInsights() async {
        let (sut, _, _) = await makeViewModel()

        let empty = makeSnapshot()
        #expect(sut.hasSleepInsights(for: empty) == false)
        #expect(sut.hasActivityInsights(for: empty) == false)

        let withSleepDebt = InsightsSnapshot(
            readiness: nil,
            baselineDays: 0,
            baselineTargetDays: 14,
            baselineComplete: false,
            deepSleepDebt: DeepSleepDebtResult(averageDeepMinutes: 100, baselineDeepMinutes: 145, deficitMinutes: 45),
            sleepPerformance: nil,
            remTrend: nil,
            sleepRegularity: nil,
            trainingLoad: nil,
            intensityDistribution: nil,
            recoveryGap: nil,
            consistency: nil,
            weeklyStructure: nil,
            deepSleepNights: [],
            remNights: [],
            workloadDays: [],
            intensityDays: [],
            nocturnalHrv: []
        )
        #expect(sut.hasSleepInsights(for: withSleepDebt) == true)
        #expect(sut.hasActivityInsights(for: withSleepDebt) == false)

        let withRecoveryGap = InsightsSnapshot(
            readiness: nil,
            baselineDays: 0,
            baselineTargetDays: 14,
            baselineComplete: false,
            deepSleepDebt: nil,
            sleepPerformance: nil,
            remTrend: nil,
            sleepRegularity: nil,
            trainingLoad: nil,
            intensityDistribution: nil,
            recoveryGap: RecoveryGapResult(suppressedNights: 3, baselineHrv: 45),
            consistency: nil,
            weeklyStructure: nil,
            deepSleepNights: [],
            remNights: [],
            workloadDays: [],
            intensityDays: [],
            nocturnalHrv: []
        )
        #expect(sut.hasSleepInsights(for: withRecoveryGap) == false)
        #expect(sut.hasActivityInsights(for: withRecoveryGap) == true)
    }

    @Test
    func placeholderKindIsBalancedWhenMinutesSufficient() async {
        let (sut, _, _) = await makeViewModel()

        // At least four intensity days: the week-scale computers had
        // input, so "no insight fired" reads as genuinely balanced.
        #expect(sut.placeholderKind(for: makeSnapshot(intensityDayCount: 4)) == .balanced)
        #expect(sut.placeholderKind(for: makeSnapshot(intensityDayCount: 7)) == .balanced)
    }

    @Test
    func placeholderKindIsInsufficientDataWhenMinutesMissing() async {
        let (sut, _, _) = await makeViewModel()

        // Fewer than four intensity days, including empty: the computers
        // had no input, so the placeholder must not claim balanced trends.
        #expect(sut.placeholderKind(for: makeSnapshot(intensityDayCount: 0)) == .insufficientData)
        #expect(sut.placeholderKind(for: makeSnapshot(intensityDayCount: 3)) == .insufficientData)
    }

    @Test
    func placeholderKindIsNoRecordedActivityWhenRecordedWeekIsAllZero() async {
        let (sut, _, _) = await makeViewModel()

        // Four or more intensity days, but every recorded minute is zero:
        // the week-scale computers bail on a zero total, so the balanced
        // claim is unverifiable and the rest-week placeholder renders.
        #expect(
            sut.placeholderKind(for: makeSnapshot(intensityDayCount: 4, moderateMinutes: 0))
                == .noRecordedActivity
        )
        #expect(
            sut.placeholderKind(for: makeSnapshot(intensityDayCount: 7, moderateMinutes: 0))
                == .noRecordedActivity
        )

        // A single active day in an otherwise zero week is recorded
        // activity, so the balanced placeholder stays — for moderate and
        // for vigorous minutes alike.
        let oneModerateDay = makeSnapshot(intensityDays: [
            DailyIntensity(day: Date(), moderateMinutes: 0, vigorousMinutes: 0),
            DailyIntensity(day: Date(), moderateMinutes: 0, vigorousMinutes: 0),
            DailyIntensity(day: Date(), moderateMinutes: 0, vigorousMinutes: 0),
            DailyIntensity(day: Date(), moderateMinutes: 12, vigorousMinutes: 0),
        ])
        #expect(sut.placeholderKind(for: oneModerateDay) == .balanced)
        let oneVigorousDay = makeSnapshot(intensityDays: [
            DailyIntensity(day: Date(), moderateMinutes: 0, vigorousMinutes: 0),
            DailyIntensity(day: Date(), moderateMinutes: 0, vigorousMinutes: 0),
            DailyIntensity(day: Date(), moderateMinutes: 0, vigorousMinutes: 0),
            DailyIntensity(day: Date(), moderateMinutes: 0, vigorousMinutes: 5),
        ])
        #expect(sut.placeholderKind(for: oneVigorousDay) == .balanced)
    }

    @Test
    func explainMissingActivitySectionWhenNoInsightAndNoRecordedMinutes() async {
        let (sut, _, _) = await makeViewModel()

        // No activity insight fired and the trailing week carries no minute
        // input at all: the absent Activity section is explained.
        #expect(sut.shouldExplainMissingActivitySection(for: makeSnapshot(intensityDayCount: 0)) == true)

        // A recorded but all-zero week is the same lack of input.
        #expect(
            sut.shouldExplainMissingActivitySection(for: makeSnapshot(intensityDayCount: 4, moderateMinutes: 0))
                == true
        )
    }

    @Test
    func noExplanationWhenPositiveMinutesExistButNoActivityInsightFired() async {
        let (sut, _, _) = await makeViewModel()

        // Recorded activity exists and no threshold crossed: the section
        // absence is genuine and needs no explanation.
        #expect(sut.shouldExplainMissingActivitySection(for: makeSnapshot(intensityDayCount: 4)) == false)
        #expect(sut.shouldExplainMissingActivitySection(for: makeSnapshot(intensityDayCount: 7)) == false)
    }

    @Test
    func noExplanationWhenActivityInsightFiredWithoutMinutes() async {
        let (sut, _, _) = await makeViewModel()

        // recoveryGap is HRV-driven and can fire with an empty intensity
        // week: the Activity section renders, so no note appears.
        let snapshot = InsightsSnapshot(
            readiness: nil,
            baselineDays: 20,
            baselineTargetDays: 14,
            baselineComplete: true,
            deepSleepDebt: nil,
            sleepPerformance: nil,
            remTrend: nil,
            sleepRegularity: nil,
            trainingLoad: nil,
            intensityDistribution: nil,
            recoveryGap: RecoveryGapResult(suppressedNights: 3, baselineHrv: 45),
            consistency: nil,
            weeklyStructure: nil,
            deepSleepNights: [],
            remNights: [],
            workloadDays: [],
            intensityDays: [],
            nocturnalHrv: []
        )
        #expect(sut.hasActivityInsights(for: snapshot) == true)
        #expect(sut.shouldExplainMissingActivitySection(for: snapshot) == false)
    }

    private func makeSnapshot(intensityDayCount: Int = 0, moderateMinutes: Double = 30) -> InsightsSnapshot {
        makeSnapshot(intensityDays: (0..<intensityDayCount).map { _ in
            DailyIntensity(day: Date(), moderateMinutes: moderateMinutes, vigorousMinutes: 0)
        })
    }

    private func makeSnapshot(intensityDays: [DailyIntensity]) -> InsightsSnapshot {
        InsightsSnapshot(
            readiness: ReadinessScore(
                score: 86,
                hrvSubScore: 90,
                rhrSubScore: 70,
                sleepSubScore: 80,
                loadSubScore: 100,
                recoverySubScore: 100
            ),
            baselineDays: 20,
            baselineTargetDays: 14,
            baselineComplete: true,
            deepSleepDebt: nil,
            sleepPerformance: nil,
            remTrend: nil,
            sleepRegularity: nil,
            trainingLoad: nil,
            intensityDistribution: nil,
            recoveryGap: nil,
            consistency: nil,
            weeklyStructure: nil,
            deepSleepNights: [],
            remNights: [],
            workloadDays: [],
            intensityDays: intensityDays,
            nocturnalHrv: []
        )
    }

    private func makeViewModel() async
        -> (InsightsScreenViewModel, HealthInsightsUseCaseProtocolMock, TestStreamSource<String?>)
    {
        let dataDeviceIdSource = TestStreamSource<String?>()
        let stateUseCase = DashboardStateUseCaseProtocolMock()
        stateUseCase.executeDashboardStateSnapshotReturnValue = DashboardStateSnapshot(
            connectionState: AsyncStream { _ in },
            connectedDevice: AsyncStream { _ in },
            bluetoothState: AsyncStream { _ in },
            dataDeviceId: dataDeviceIdSource.stream,
            error: AsyncStream { _ in },
            syncState: AsyncStream { _ in },
            discoveredFiles: AsyncStream { _ in },
            downloadProgress: AsyncStream { _ in },
            batteryLevel: AsyncStream { _ in },
            lastSyncDate: AsyncStream { _ in }
        )
        let useCase = HealthInsightsUseCaseProtocolMock()
        useCase.executeDeviceIdStringNowDateInsightsSnapshotReturnValue = makeSnapshot()
        let sut = InsightsScreenViewModel(useCase: useCase, stateUseCase: stateUseCase)
        #expect(await dataDeviceIdSource.waitForSubscription())
        return (sut, useCase, dataDeviceIdSource)
    }
}
