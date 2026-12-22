import Foundation
import Testing
@testable import GarminSyncIos

struct DashboardStateUseCaseTests {
    @Test
    func dataDeviceIdIsConnectedDeviceIdWhileConnected() async {
        let (useCase, connectedDeviceSource, lastDeviceIdSource) = makeUseCase()
        let connectedId = UUID()
        let retainedId = UUID()
        let collector = StreamCollector<String?>()
        _ = startCollecting(useCase.execute().dataDeviceId, into: collector)
        #expect(await connectedDeviceSource.waitForSubscription())
        #expect(await lastDeviceIdSource.waitForSubscription())

        // The registration repository holds a different retained id; the
        // connected device must win.
        lastDeviceIdSource.yield(retainedId)
        connectedDeviceSource.yield(GarminDevice(id: connectedId, name: "Test Device"))

        #expect(await waitUntil { collector.count == 1 })
        #expect(collector.values == [connectedId.uuidString])
    }

    @Test
    func dataDeviceIdIsRetainedIdWhileDisconnected() async {
        let (useCase, connectedDeviceSource, lastDeviceIdSource) = makeUseCase()
        let retainedId = UUID()
        let collector = StreamCollector<String?>()
        _ = startCollecting(useCase.execute().dataDeviceId, into: collector)
        #expect(await connectedDeviceSource.waitForSubscription())
        #expect(await lastDeviceIdSource.waitForSubscription())

        connectedDeviceSource.yield(nil)
        lastDeviceIdSource.yield(retainedId)

        #expect(await waitUntil { collector.count == 1 })
        #expect(collector.values == [retainedId.uuidString])
    }

    @Test
    func dataDeviceIdIsNilWhenDisconnectedWithoutRetainedId() async {
        let (useCase, connectedDeviceSource, lastDeviceIdSource) = makeUseCase()
        let collector = StreamCollector<String?>()
        _ = startCollecting(useCase.execute().dataDeviceId, into: collector)
        #expect(await connectedDeviceSource.waitForSubscription())
        #expect(await lastDeviceIdSource.waitForSubscription())

        connectedDeviceSource.yield(nil)
        lastDeviceIdSource.yield(nil)

        #expect(await waitUntil { collector.count == 1 })
        #expect(collector.values == [nil])
    }

    @Test
    func dataDeviceIdFallsBackToRetainedIdAfterDisconnect() async {
        let (useCase, connectedDeviceSource, lastDeviceIdSource) = makeUseCase()
        let connectedId = UUID()
        let retainedId = UUID()
        let collector = StreamCollector<String?>()
        _ = startCollecting(useCase.execute().dataDeviceId, into: collector)
        #expect(await connectedDeviceSource.waitForSubscription())
        #expect(await lastDeviceIdSource.waitForSubscription())

        lastDeviceIdSource.yield(retainedId)
        connectedDeviceSource.yield(GarminDevice(id: connectedId, name: "Test Device"))

        #expect(await waitUntil { collector.count == 1 })
        #expect(collector.values == [connectedId.uuidString])

        connectedDeviceSource.yield(nil)

        #expect(await waitUntil { collector.count == 2 })
        #expect(collector.values == [connectedId.uuidString, retainedId.uuidString])
    }

    private func makeUseCase() -> (
        DashboardStateUseCase,
        TestStreamSource<GarminDevice?>,
        TestStreamSource<UUID?>
    ) {
        let connectedDeviceSource = TestStreamSource<GarminDevice?>()
        let lastDeviceIdSource = TestStreamSource<UUID?>()

        let deviceRepository = GarminDeviceRepositoryMock()
        deviceRepository.underlyingConnectionState = TestStreamSource<GarminConnectionState>().stream
        deviceRepository.underlyingConnectedDevice = connectedDeviceSource.stream
        deviceRepository.underlyingBluetoothState = TestStreamSource<BluetoothState>().stream
        deviceRepository.underlyingError = TestStreamSource<GarminSyncError?>().stream
        deviceRepository.underlyingIsScanning = TestStreamSource<Bool>().stream
        deviceRepository.underlyingDiscoveredDevices = TestStreamSource<[GarminDevice]>().stream
        deviceRepository.underlyingHasLastKnownDevice = TestStreamSource<Bool>().stream

        let fileSyncRepository = GarminFileSyncRepositoryMock()
        fileSyncRepository.underlyingSyncState = TestStreamSource<GarminSyncState>().stream
        fileSyncRepository.underlyingDiscoveredFiles = TestStreamSource<[GarminSyncFile]>().stream
        fileSyncRepository.underlyingDownloadProgress = TestStreamSource<DownloadProgress?>().stream
        fileSyncRepository.underlyingFileProcessingEvents = TestStreamSource<FileProcessingEvent>().stream
        fileSyncRepository.underlyingBatteryLevel = TestStreamSource<Int?>().stream
        fileSyncRepository.underlyingLastSyncDate = TestStreamSource<Date?>().stream

        let registrationRepository = DeviceRegistrationRepositoryMock()
        registrationRepository.underlyingIsDeviceRegistered = false
        registrationRepository.underlyingIsDeviceRegisteredStream = TestStreamSource<Bool>().stream
        registrationRepository.underlyingLastConnectedDeviceIdStream = lastDeviceIdSource.stream

        let useCase = DashboardStateUseCase(
            deviceRepository: deviceRepository,
            fileSyncRepository: fileSyncRepository,
            registrationRepository: registrationRepository
        )
        return (useCase, connectedDeviceSource, lastDeviceIdSource)
    }
}
