import Foundation
import Testing
@testable import GarminSyncIos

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

    private func makeSnapshot() -> InsightsSnapshot {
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
            intensityDays: [],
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
