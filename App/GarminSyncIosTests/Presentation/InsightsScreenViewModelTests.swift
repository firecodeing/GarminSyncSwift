import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct InsightsScreenViewModelTests {
    @Test
    func loadPopulatesSnapshotForDataDeviceWithoutConnection() async {
        let (sut, useCase, dataDeviceIdSubject) = makeViewModel()
        let deviceId = UUID().uuidString
        let snapshot = makeSnapshot()
        useCase.executeDeviceIdStringNowDateInsightsSnapshotReturnValue = snapshot

        // No device is ever connected: the fallback data device id drives
        // the load and populates the persisted insights.
        dataDeviceIdSubject.send(deviceId)
        sut.load()
        await waitUntil { sut.snapshot != nil }

        #expect(sut.snapshot == snapshot)
        #expect(sut.isLoading == false)
        let calls = useCase.executeDeviceIdStringNowDateInsightsSnapshotReceivedInvocations
        #expect(calls.map { $0.deviceId } == [deviceId])
    }

    @Test
    func snapshotClearedWhenDataDeviceIdBecomesNil() async {
        let (sut, useCase, dataDeviceIdSubject) = makeViewModel()
        let deviceId = UUID().uuidString
        useCase.executeDeviceIdStringNowDateInsightsSnapshotReturnValue = makeSnapshot()

        dataDeviceIdSubject.send(deviceId)
        sut.load()
        await waitUntil { sut.snapshot != nil }

        // The data device is forgotten: the snapshot clears.
        dataDeviceIdSubject.send(nil)

        #expect(sut.snapshot == nil)
        #expect(sut.dataDeviceId == nil)
    }

    @Test
    func loadWithoutDataDeviceClearsSnapshot() async {
        let (sut, useCase, _) = makeViewModel()

        sut.load()

        #expect(sut.snapshot == nil)
        #expect(sut.isLoading == false)
        #expect(useCase.executeDeviceIdStringNowDateInsightsSnapshotCallsCount == 0)
    }

    @Test
    func loadIsOnDemandOnly() async {
        let (sut, useCase, dataDeviceIdSubject) = makeViewModel()
        let deviceId = UUID().uuidString

        // Knowing a data device does not trigger a load by itself (D3).
        dataDeviceIdSubject.send(deviceId)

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

    private func waitUntil(_ condition: () -> Bool) async {
        var remaining = 200
        while remaining > 0 && !condition() {
            try? await Task.sleep(for: .milliseconds(10))
            remaining -= 1
        }
    }

    private func makeViewModel()
        -> (InsightsScreenViewModel, HealthInsightsUseCaseProtocolMock, PassthroughSubject<String?, Never>)
    {
        let dataDeviceIdSubject = PassthroughSubject<String?, Never>()
        let stateUseCase = DashboardStateUseCaseProtocolMock()
        stateUseCase.executeDashboardStateSnapshotReturnValue = DashboardStateSnapshot(
            connectionState: PassthroughSubject<GarminConnectionState, Never>().eraseToAnyPublisher(),
            connectedDevice: PassthroughSubject<GarminDevice?, Never>().eraseToAnyPublisher(),
            bluetoothState: PassthroughSubject<BluetoothState, Never>().eraseToAnyPublisher(),
            dataDeviceId: dataDeviceIdSubject.eraseToAnyPublisher(),
            error: PassthroughSubject<GarminSyncError?, Never>().eraseToAnyPublisher(),
            syncState: PassthroughSubject<GarminSyncState, Never>().eraseToAnyPublisher(),
            discoveredFiles: PassthroughSubject<[GarminSyncFile], Never>().eraseToAnyPublisher(),
            downloadProgress: PassthroughSubject<DownloadProgress?, Never>().eraseToAnyPublisher(),
            batteryLevel: PassthroughSubject<Int?, Never>().eraseToAnyPublisher(),
            lastSyncDate: PassthroughSubject<Date?, Never>().eraseToAnyPublisher()
        )
        let useCase = HealthInsightsUseCaseProtocolMock()
        useCase.executeDeviceIdStringNowDateInsightsSnapshotReturnValue = makeSnapshot()
        let sut = InsightsScreenViewModel(useCase: useCase, stateUseCase: stateUseCase)
        return (sut, useCase, dataDeviceIdSubject)
    }
}
