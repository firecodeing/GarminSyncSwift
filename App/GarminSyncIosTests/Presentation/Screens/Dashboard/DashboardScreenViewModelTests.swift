import Foundation
import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct DashboardScreenViewModelTests {
    private struct Fixture {
        let sut: DashboardScreenViewModel
        let syncPipeline: SyncPipelineUseCaseProtocolMock
        let healthStatsUseCase: DashboardHealthStatsUseCaseProtocolMock
        let myDayStatsUseCase: MyDayStatsUseCaseProtocolMock
        let insightsUseCase: HealthInsightsUseCaseProtocolMock
        let connectionState: TestStreamSource<GarminConnectionState>
        let connectedDevice: TestStreamSource<GarminDevice?>
        let error: TestStreamSource<GarminSyncError?>
        let progress: TestStreamSource<PipelineProgress>
        let bluetoothState: TestStreamSource<BluetoothState>
        let dataDeviceId: TestStreamSource<String?>
    }

    @Test
    func connectionStateUpdatesFromStateUseCase() async {
        let fixture = await makeViewModel()

        fixture.connectionState.yield(.reconnecting)

        #expect(await waitUntil { fixture.sut.connectionState == .reconnecting })
    }

    @Test
    func connectedDeviceUpdatesFromStateUseCase() async {
        let fixture = await makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")

        fixture.connectedDevice.yield(device)

        #expect(await waitUntil { fixture.sut.connectedDevice == device })
    }

    @Test
    func bluetoothStateUpdatesFromStateUseCase() async {
        let fixture = await makeViewModel()

        fixture.bluetoothState.yield(.poweredOff)

        #expect(await waitUntil { fixture.sut.bluetoothState == .poweredOff })
    }

    @Test
    func dataDeviceIdUpdatesFromStateUseCase() async {
        let fixture = await makeViewModel()

        fixture.dataDeviceId.yield("device-1")

        #expect(await waitUntil { fixture.sut.dataDeviceId == "device-1" })
    }

    @Test
    func errorMessageUpdatesFromStateUseCaseAndDismissClears() async {
        let fixture = await makeViewModel()

        fixture.error.yield(.connectionFailed(deviceName: "Test Device"))
        #expect(await waitUntil { fixture.sut.errorMessage == "Failed to connect to Test Device" })

        fixture.sut.dismissError()
        #expect(fixture.sut.errorMessage == nil)
    }

    @Test
    func pipelineProgressUpdatesFromSyncPipeline() async {
        let fixture = await makeViewModel()
        let progress = PipelineProgress(
            stage: .downloadingFiles(total: 5, current: nil, completed: 0),
            stageFraction: 0.5,
            overallFraction: 0.4
        )

        fixture.progress.yield(progress)

        #expect(await waitUntil { fixture.sut.pipelineProgress == progress })
    }

    @Test
    func errorMessageSetWhenPipelineFails() async {
        let fixture = await makeViewModel()

        fixture.progress.yield(PipelineProgress(
            stage: .failed(.connectionFailed(deviceName: "Test Device")),
            stageFraction: 0,
            overallFraction: 0.5
        ))

        #expect(await waitUntil { fixture.sut.errorMessage == "Failed to connect to Test Device" })
    }

    @Test
    func syncForwardsToSyncPipeline() async {
        let fixture = await makeViewModel()

        fixture.sut.sync()

        #expect(await waitUntil { fixture.syncPipeline.executeVoidCallsCount == 1 })
    }

    @Test
    func isSyncBusyReturnsTrueWhenPipelineActive() async {
        let fixture = await makeViewModel()
        let progress = PipelineProgress(
            stage: .downloadingFiles(total: 5, current: nil, completed: 0),
            stageFraction: 0.5,
            overallFraction: 0.4
        )

        fixture.progress.yield(progress)

        #expect(await waitUntil { fixture.sut.isSyncBusy == true })
    }

    @Test
    func isSyncBusyReturnsFalseWhenPipelineIdle() async {
        let fixture = await makeViewModel()

        #expect(fixture.sut.isSyncBusy == false)
    }

    @Test
    func syncDisabledWhenDisconnectedOrBusy() async {
        let fixture = await makeViewModel()

        fixture.connectionState.yield(.disconnected)
        fixture.progress.yield(PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0))
        #expect(await waitUntil { fixture.sut.syncDisabled })

        fixture.connectionState.yield(.connected)
        fixture.progress.yield(PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0))
        #expect(await waitUntil { !fixture.sut.syncDisabled })

        fixture.progress.yield(PipelineProgress(
            stage: .downloadingFiles(total: 5, current: nil, completed: 0),
            stageFraction: 0.5,
            overallFraction: 0.4
        ))
        #expect(await waitUntil { fixture.sut.syncDisabled })
    }

    @Test
    func statsLoadForDataDeviceWithoutConnection() async {
        let fixture = await makeViewModel()
        let deviceId = UUID().uuidString
        let point = HeartRatePoint(timestamp: Date(), heartRate: 132)
        let snapshot = DashboardHealthStatsSnapshot(
            lastHeartRate: point,
            heartRateHistory: [point],
            dailyActivity: [DailyActivityTotal(
                date: Date(), steps: 100, calories: 50, activeCalories: 30,
                moderateMinutes: 10, vigorousMinutes: 2, distance: 800, ascent: 25
            )]
        )
        fixture.healthStatsUseCase
            .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReturnValue = snapshot
        let myDaySnapshot = MyDayStatsSnapshot(lastSyncDate: Date())
        fixture.myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = myDaySnapshot

        // No device is ever connected: the fallback data device id drives
        // the load and populates the persisted stats.
        fixture.dataDeviceId.yield(deviceId)
        #expect(await waitUntil { fixture.sut.lastHeartRate == point })

        #expect(fixture.sut.lastHeartRate == point)
        #expect(fixture.sut.dailyActivity.count == 1)
        #expect(fixture.sut.myDayStats == myDaySnapshot)
        let calls = fixture.healthStatsUseCase
            .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReceivedInvocations
        #expect(calls.map { $0.deviceId } == [deviceId])
        let myDayCalls = fixture.myDayStatsUseCase
            .executeDeviceIdStringNowDateMyDayStatsSnapshotReceivedInvocations
        #expect(myDayCalls.map { $0.deviceId } == [deviceId])
    }

    @Test
    func statsStayEmptyWhenUseCaseReturnsEmptySnapshot() async {
        let fixture = await makeViewModel()

        fixture.dataDeviceId.yield(UUID().uuidString)
        #expect(
            await waitUntil {
                fixture.healthStatsUseCase
                    .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 1
            }
        )

        #expect(fixture.sut.lastHeartRate == nil)
        #expect(fixture.sut.dailyActivity.isEmpty)
    }

    @Test
    func lastHeartRateFromPreviousDayIsNotShown() async {
        let fixture = await makeViewModel()
        let deviceId = UUID().uuidString
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        let point = HeartRatePoint(timestamp: yesterday, heartRate: 132)
        fixture.healthStatsUseCase
            .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReturnValue =
            DashboardHealthStatsSnapshot(lastHeartRate: point, heartRateHistory: [point], dailyActivity: [])
        let myDaySnapshot = MyDayStatsSnapshot(lastSyncDate: Date())
        fixture.myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = myDaySnapshot

        fixture.dataDeviceId.yield(deviceId)

        // myDayStats is assigned after lastHeartRate in the same Main-actor
        // block, so awaiting it guarantees the filtered value has landed.
        #expect(await waitUntil { fixture.sut.myDayStats == myDaySnapshot })
        #expect(fixture.sut.lastHeartRate == nil)
        #expect(fixture.sut.heartRateValue == "—")
    }

    @Test
    func lastHeartRateFromTodayIsShown() async {
        let fixture = await makeViewModel()
        let deviceId = UUID().uuidString
        let point = HeartRatePoint(timestamp: Date(), heartRate: 132)
        fixture.healthStatsUseCase
            .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReturnValue =
            DashboardHealthStatsSnapshot(lastHeartRate: point, heartRateHistory: [point], dailyActivity: [])

        fixture.dataDeviceId.yield(deviceId)

        #expect(await waitUntil { fixture.sut.lastHeartRate == point })
        #expect(fixture.sut.heartRateValue == "132 bpm")
    }

    @Test
    func statsRetainedWhenDeviceDisconnects() async {
        let fixture = await makeViewModel()
        let deviceId = UUID().uuidString
        let point = HeartRatePoint(timestamp: Date(), heartRate: 132)
        fixture.healthStatsUseCase
            .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReturnValue =
            DashboardHealthStatsSnapshot(lastHeartRate: point, heartRateHistory: [point], dailyActivity: [])
        let myDaySnapshot = MyDayStatsSnapshot(lastSyncDate: Date())
        fixture.myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = myDaySnapshot
        fixture.dataDeviceId.yield(deviceId)
        #expect(await waitUntil { fixture.sut.lastHeartRate == point })

        // The watch drops: the connection clears, but the data device — and
        // with it the persisted stats — stays.
        fixture.connectedDevice.yield(nil)
        #expect(await waitUntil { fixture.sut.connectedDevice == nil })

        #expect(fixture.sut.lastHeartRate == point)
        #expect(fixture.sut.myDayStats == myDaySnapshot)
        #expect(
            fixture.healthStatsUseCase
                .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 1
        )
    }

    @Test
    func statsClearedWhenDataDeviceIdBecomesNil() async {
        let fixture = await makeViewModel()
        let point = HeartRatePoint(timestamp: Date(), heartRate: 132)
        fixture.healthStatsUseCase
            .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReturnValue =
            DashboardHealthStatsSnapshot(lastHeartRate: point, heartRateHistory: [point], dailyActivity: [])
        let myDaySnapshot = MyDayStatsSnapshot(lastSyncDate: Date())
        fixture.myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = myDaySnapshot
        fixture.dataDeviceId.yield(UUID().uuidString)
        #expect(await waitUntil { fixture.sut.lastHeartRate == point })

        fixture.dataDeviceId.yield(nil)

        #expect(await waitUntil { fixture.sut.lastHeartRate == nil })
        #expect(fixture.sut.dailyActivity.isEmpty)
        #expect(fixture.sut.myDayStats == MyDayStatsSnapshot())
    }

    @Test
    func statsReloadWhenSyncPipelineCompletes() async {
        let fixture = await makeViewModel()
        fixture.dataDeviceId.yield(UUID().uuidString)
        #expect(
            await waitUntil {
                fixture.healthStatsUseCase
                    .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 1
            }
        )

        fixture.progress.yield(PipelineProgress(
            stage: .completed,
            stageFraction: 1,
            overallFraction: 1
        ))

        #expect(
            await waitUntil {
                fixture.healthStatsUseCase
                    .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 2
            }
        )
        #expect(
            fixture.healthStatsUseCase
                .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 2
        )
    }

    @Test
    func statsLoadOnDemand() async {
        let fixture = await makeViewModel()
        fixture.dataDeviceId.yield(UUID().uuidString)
        #expect(
            await waitUntil {
                fixture.healthStatsUseCase
                    .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 1
            }
        )

        fixture.sut.loadHealthStats()

        #expect(
            await waitUntil {
                fixture.healthStatsUseCase
                    .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 2
            }
        )
        #expect(
            fixture.healthStatsUseCase
                .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 2
        )
    }

    @Test
    func readinessLoadsFromInsightsPipeline() async {
        let fixture = await makeViewModel()
        let score = ReadinessScore(
            score: 86,
            hrvSubScore: 90,
            rhrSubScore: 70,
            sleepSubScore: 80,
            loadSubScore: 100,
            recoverySubScore: 100
        )
        fixture.insightsUseCase.executeDeviceIdStringNowDateInsightsSnapshotReturnValue =
            makeInsightsSnapshot(readiness: score)

        fixture.dataDeviceId.yield(UUID().uuidString)

        #expect(await waitUntil { fixture.sut.readiness == score })
        #expect(
            fixture.insightsUseCase.executeDeviceIdStringNowDateInsightsSnapshotCallsCount == 1
        )
    }

    @Test
    func readinessStaysNilWhenBaselineIsIncomplete() async {
        let fixture = await makeViewModel()

        fixture.dataDeviceId.yield(UUID().uuidString)

        #expect(
            await waitUntil {
                fixture.insightsUseCase.executeDeviceIdStringNowDateInsightsSnapshotCallsCount == 1
            }
        )
        #expect(fixture.sut.readiness == nil)
    }

    @Test
    func readinessClearedWhenDataDeviceIdBecomesNil() async {
        let fixture = await makeViewModel()
        let score = ReadinessScore(
            score: 86,
            hrvSubScore: 90,
            rhrSubScore: 70,
            sleepSubScore: 80,
            loadSubScore: 100,
            recoverySubScore: 100
        )
        fixture.insightsUseCase.executeDeviceIdStringNowDateInsightsSnapshotReturnValue =
            makeInsightsSnapshot(readiness: score)
        fixture.dataDeviceId.yield(UUID().uuidString)
        #expect(await waitUntil { fixture.sut.readiness == score })

        fixture.dataDeviceId.yield(nil)

        #expect(await waitUntil { fixture.sut.readiness == nil })
    }

    @Test
    func latestActivityTotalReturnsTodaysTotal() async {
        let fixture = await makeViewModel()
        let today = DailyActivityTotal(date: Date(), steps: 100, calories: 50)

        fixture.sut.dailyActivity = [today]

        #expect(fixture.sut.latestActivityTotal == today)
        #expect(fixture.sut.stepsValue == "100")
    }

    @Test
    func latestActivityTotalDoesNotFallBackToPreviousDay() async {
        let fixture = await makeViewModel()
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        let older = DailyActivityTotal(date: yesterday, steps: 100, calories: 50)
        let todayEmpty = DailyActivityTotal(date: Date(), steps: nil, calories: nil)

        fixture.sut.dailyActivity = [older, todayEmpty]

        #expect(fixture.sut.latestActivityTotal == nil)
        #expect(fixture.sut.stepsValue == "—")
        #expect(fixture.sut.activeCaloriesValue == "—")
    }

    @Test
    func latestActivityTotalIsNilWithoutSyncedData() async {
        let fixture = await makeViewModel()

        #expect(fixture.sut.latestActivityTotal == nil)
    }

    @Test
    func greetingReturnsTimeOfDayGreeting() async {
        let fixture = await makeViewModel()

        #expect(["Good morning", "Good afternoon", "Good evening"].contains(fixture.sut.greeting))
    }

    @Test
    func todayTitleFormatsToday() async {
        let fixture = await makeViewModel()

        #expect(fixture.sut.todayTitle == DateFormatters.dayTitle(Date()))
    }

    @Test
    func syncSubtitleIsNilWithoutLastSync() async {
        let fixture = await makeViewModel()

        #expect(fixture.sut.syncSubtitle == nil)
    }

    @Test
    func syncSubtitleFormatsLastSyncDate() async {
        let fixture = await makeViewModel()
        let date = Date(timeIntervalSince1970: 1_772_000_000)
        fixture.sut.myDayStats = MyDayStatsSnapshot(lastSyncDate: date)

        #expect(fixture.sut.syncSubtitle == "Synced \(DateFormatters.headerDate(date))")
    }

    @Test
    func connectionWarningIsNilWhenConnected() async {
        let fixture = await makeViewModel()

        fixture.connectionState.yield(.connected)
        #expect(await waitUntil { fixture.sut.connectionState == .connected })

        #expect(fixture.sut.connectionWarning == nil)
    }

    @Test
    func connectionWarningBluetoothVariantWhenBluetoothOff() async {
        let fixture = await makeViewModel()

        fixture.connectionState.yield(.disconnected)
        fixture.bluetoothState.yield(.poweredOff)
        #expect(await waitUntil { fixture.sut.bluetoothState == .poweredOff })

        let warning = fixture.sut.connectionWarning
        #expect(warning?.systemImage == "antenna.radiowaves.left.and.right")
        #expect(warning?.title == "Bluetooth Is Off")
        #expect(warning?.message == "Turn on Bluetooth to reconnect your watch and sync new data.")
    }

    @Test
    func connectionWarningWatchVariantWhenDisconnected() async {
        let fixture = await makeViewModel()

        fixture.connectionState.yield(.disconnected)
        fixture.bluetoothState.yield(.poweredOn)
        #expect(await waitUntil { fixture.sut.bluetoothState == .poweredOn })

        let warning = fixture.sut.connectionWarning
        #expect(warning?.systemImage == "figure.run.circle")
        #expect(warning?.title == "Watch Not Connected")
        #expect(warning?.message == "Open Settings to reconnect your watch or sync your data.")
    }

    @Test
    func readinessBandLabelAndTintFollowScoreBand() async {
        let fixture = await makeViewModel()

        #expect(fixture.sut.readinessBandLabel == nil)
        #expect(fixture.sut.readinessBandTint == nil)

        fixture.sut.readiness = ReadinessScore(
            score: 86, hrvSubScore: 90, rhrSubScore: 70,
            sleepSubScore: 80, loadSubScore: 100, recoverySubScore: 100
        )
        #expect(fixture.sut.readinessBandLabel == "Ready")
        #expect(fixture.sut.readinessBandTint == .green)

        fixture.sut.readiness = ReadinessScore(
            score: 70, hrvSubScore: 70, rhrSubScore: 70,
            sleepSubScore: 70, loadSubScore: 70, recoverySubScore: 70
        )
        #expect(fixture.sut.readinessBandLabel == "Moderate")
        #expect(fixture.sut.readinessBandTint == .amber)

        fixture.sut.readiness = ReadinessScore(
            score: 50, hrvSubScore: 50, rhrSubScore: 50,
            sleepSubScore: 50, loadSubScore: 50, recoverySubScore: 50
        )
        #expect(fixture.sut.readinessBandLabel == "Recover")
        #expect(fixture.sut.readinessBandTint == .red)
    }

    @Test
    func metricValuesRenderEmDashWithoutData() async {
        let fixture = await makeViewModel()

        #expect(fixture.sut.stepsValue == "—")
        #expect(fixture.sut.activeCaloriesValue == "—")
        #expect(fixture.sut.heartRateValue == "—")
        #expect(fixture.sut.bodyBatteryValue == "—")
        #expect(fixture.sut.bodyBatterySymbol == nil)
        #expect(fixture.sut.sleepRowValue == "—")
        #expect(fixture.sut.stressRowValue == "—")
        #expect(fixture.sut.hrvRowValue == "—")
    }

    @Test
    func metricValuesFormatSyncedData() async {
        let fixture = await makeViewModel()
        fixture.sut.dailyActivity = [
            DailyActivityTotal(date: Date(), steps: 100, calories: 50, activeCalories: 30.5),
        ]
        fixture.sut.lastHeartRate = HeartRatePoint(timestamp: Date(), heartRate: 132)
        fixture.sut.myDayStats = MyDayStatsSnapshot(
            sleep: MyDayStatsSnapshot.SleepStats(
                session: MyDayStatsSnapshot.SleepSession(
                    startDate: Date(),
                    endDate: nil,
                    deepDuration: 0,
                    lightDuration: 0,
                    remDuration: 0,
                    awakeDuration: 0,
                    overallScore: 85
                )
            ),
            bodyBattery: MyDayStatsSnapshot.BodyBatteryStats(currentLevel: 80),
            stress: MyDayStatsSnapshot.StressStats(averageScore: 30),
            hrv: MyDayStatsSnapshot.HrvStats(
                summary: MyDayStatsSnapshot.HrvSummary(
                    lastNightAverage: 45,
                    baselineBalancedLower: 40,
                    baselineBalancedUpper: 50
                )
            )
        )

        #expect(fixture.sut.stepsValue == "100")
        #expect(fixture.sut.activeCaloriesValue == NumberFormatters.decimal1(30.5))
        #expect(fixture.sut.heartRateValue == "132 bpm")
        #expect(fixture.sut.bodyBatteryValue == "80")
        #expect(fixture.sut.bodyBatterySymbol == "battery.100")
        #expect(fixture.sut.sleepRowValue == "Score 85")
        #expect(fixture.sut.stressRowValue == "30 · low")
        #expect(fixture.sut.hrvRowValue == "45 ms · balanced")
    }

    @Test
    func sleepRowValueFallsBackToAssessmentScore() async {
        let fixture = await makeViewModel()
        fixture.sut.myDayStats = MyDayStatsSnapshot(
            sleep: MyDayStatsSnapshot.SleepStats(
                assessment: MyDayStatsSnapshot.SleepAssessment(
                    overallScore: 70,
                    deepScore: nil,
                    lightScore: nil,
                    remScore: nil,
                    awakeScore: nil
                )
            )
        )

        #expect(fixture.sut.sleepRowValue == "Score 70")
    }

    private func makeInsightsSnapshot(readiness: ReadinessScore?) -> InsightsSnapshot {
        InsightsSnapshot(
            readiness: readiness,
            baselineDays: 20,
            baselineTargetDays: 14,
            baselineComplete: readiness != nil,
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
            intensityDays: [],
            nocturnalHrv: []
        )
    }

    private func makeViewModel() async -> Fixture {
        let connectionState = TestStreamSource<GarminConnectionState>()
        let connectedDevice = TestStreamSource<GarminDevice?>()
        let bluetoothState = TestStreamSource<BluetoothState>()
        let dataDeviceId = TestStreamSource<String?>()
        let error = TestStreamSource<GarminSyncError?>()
        let progress = TestStreamSource<PipelineProgress>()
        let stateUseCase = DashboardStateUseCaseProtocolMock()
        stateUseCase.executeDashboardStateSnapshotReturnValue = DashboardStateSnapshot(
            connectionState: connectionState.stream,
            connectedDevice: connectedDevice.stream,
            bluetoothState: bluetoothState.stream,
            dataDeviceId: dataDeviceId.stream,
            error: error.stream,
            syncState: AsyncStream { _ in },
            discoveredFiles: AsyncStream { _ in },
            downloadProgress: AsyncStream { _ in },
            batteryLevel: AsyncStream { _ in },
            lastSyncDate: AsyncStream { _ in }
        )
        let syncPipeline = SyncPipelineUseCaseProtocolMock()
        syncPipeline.underlyingProgress = progress.stream
        let healthStatsUseCase = DashboardHealthStatsUseCaseProtocolMock()
        healthStatsUseCase
            .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReturnValue = DashboardHealthStatsSnapshot(
                lastHeartRate: nil,
                heartRateHistory: [],
                dailyActivity: []
            )
        let myDayStatsUseCase = MyDayStatsUseCaseProtocolMock()
        myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = MyDayStatsSnapshot()
        let insightsUseCase = HealthInsightsUseCaseProtocolMock()
        insightsUseCase.executeDeviceIdStringNowDateInsightsSnapshotReturnValue = makeInsightsSnapshot(readiness: nil)
        let sut = DashboardScreenViewModel(
            stateUseCase: stateUseCase,
            syncPipeline: syncPipeline,
            healthStatsUseCase: healthStatsUseCase,
            myDayStatsUseCase: myDayStatsUseCase,
            insightsUseCase: insightsUseCase
        )
        // The view model subscribes to the state streams in its init tasks;
        // await the handshakes so no driven value is lost.
        #expect(await connectionState.waitForSubscription())
        #expect(await connectedDevice.waitForSubscription())
        #expect(await bluetoothState.waitForSubscription())
        #expect(await dataDeviceId.waitForSubscription())
        #expect(await error.waitForSubscription())
        #expect(await progress.waitForSubscription())
        return Fixture(
            sut: sut,
            syncPipeline: syncPipeline,
            healthStatsUseCase: healthStatsUseCase,
            myDayStatsUseCase: myDayStatsUseCase,
            insightsUseCase: insightsUseCase,
            connectionState: connectionState,
            connectedDevice: connectedDevice,
            error: error,
            progress: progress,
            bluetoothState: bluetoothState,
            dataDeviceId: dataDeviceId
        )
    }
}
