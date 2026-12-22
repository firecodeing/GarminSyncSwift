import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct DashboardStateUseCaseTests {
    @Test
    func dataDeviceIdIsConnectedDeviceIdWhileConnected() {
        let (useCase, connectedDeviceSubject, lastDeviceIdSubject) = makeUseCase()
        let connectedId = UUID()
        let retainedId = UUID()
        var received: [String?] = []
        let cancellable = useCase.execute().dataDeviceId.sink { received.append($0) }

        // The registration repository holds a different retained id; the
        // connected device must win.
        lastDeviceIdSubject.send(retainedId)
        connectedDeviceSubject.send(GarminDevice(id: connectedId, name: "Test Device"))

        #expect(received == [connectedId.uuidString])
        cancellable.cancel()
    }

    @Test
    func dataDeviceIdIsRetainedIdWhileDisconnected() {
        let (useCase, connectedDeviceSubject, lastDeviceIdSubject) = makeUseCase()
        let retainedId = UUID()
        var received: [String?] = []
        let cancellable = useCase.execute().dataDeviceId.sink { received.append($0) }

        connectedDeviceSubject.send(nil)
        lastDeviceIdSubject.send(retainedId)

        #expect(received == [retainedId.uuidString])
        cancellable.cancel()
    }

    @Test
    func dataDeviceIdIsNilWhenDisconnectedWithoutRetainedId() {
        let (useCase, connectedDeviceSubject, lastDeviceIdSubject) = makeUseCase()
        var received: [String?] = []
        let cancellable = useCase.execute().dataDeviceId.sink { received.append($0) }

        connectedDeviceSubject.send(nil)
        lastDeviceIdSubject.send(nil)

        #expect(received == [nil])
        cancellable.cancel()
    }

    @Test
    func dataDeviceIdFallsBackToRetainedIdAfterDisconnect() {
        let (useCase, connectedDeviceSubject, lastDeviceIdSubject) = makeUseCase()
        let connectedId = UUID()
        let retainedId = UUID()
        var received: [String?] = []
        let cancellable = useCase.execute().dataDeviceId.sink { received.append($0) }

        lastDeviceIdSubject.send(retainedId)
        connectedDeviceSubject.send(GarminDevice(id: connectedId, name: "Test Device"))
        connectedDeviceSubject.send(nil)

        #expect(received == [connectedId.uuidString, retainedId.uuidString])
        cancellable.cancel()
    }

    private func makeUseCase() -> (
        DashboardStateUseCase,
        PassthroughSubject<GarminDevice?, Never>,
        PassthroughSubject<UUID?, Never>
    ) {
        let connectedDeviceSubject = PassthroughSubject<GarminDevice?, Never>()
        let lastDeviceIdSubject = PassthroughSubject<UUID?, Never>()
        let connectionStateSubject = PassthroughSubject<GarminConnectionState, Never>()
        let bluetoothStateSubject = PassthroughSubject<BluetoothState, Never>()
        let errorSubject = PassthroughSubject<GarminSyncError?, Never>()
        let syncStateSubject = PassthroughSubject<GarminSyncState, Never>()
        let discoveredFilesSubject = PassthroughSubject<[GarminSyncFile], Never>()
        let downloadProgressSubject = PassthroughSubject<DownloadProgress?, Never>()
        let batteryLevelSubject = PassthroughSubject<Int?, Never>()
        let lastSyncDateSubject = PassthroughSubject<Date?, Never>()

        let deviceRepository = GarminDeviceRepositoryMock()
        deviceRepository.underlyingConnectionState = connectionStateSubject.eraseToAnyPublisher()
        deviceRepository.underlyingConnectedDevice = connectedDeviceSubject.eraseToAnyPublisher()
        deviceRepository.underlyingBluetoothState = bluetoothStateSubject.eraseToAnyPublisher()
        deviceRepository.underlyingError = errorSubject.eraseToAnyPublisher()

        let fileSyncRepository = GarminFileSyncRepositoryMock()
        fileSyncRepository.underlyingSyncState = syncStateSubject.eraseToAnyPublisher()
        fileSyncRepository.underlyingDiscoveredFiles = discoveredFilesSubject.eraseToAnyPublisher()
        fileSyncRepository.underlyingDownloadProgress = downloadProgressSubject.eraseToAnyPublisher()
        fileSyncRepository.underlyingBatteryLevel = batteryLevelSubject.eraseToAnyPublisher()
        fileSyncRepository.underlyingLastSyncDate = lastSyncDateSubject.eraseToAnyPublisher()

        let registrationRepository = DeviceRegistrationRepositoryMock()
        registrationRepository.underlyingLastConnectedDeviceIdPublisher = lastDeviceIdSubject.eraseToAnyPublisher()

        let useCase = DashboardStateUseCase(
            deviceRepository: deviceRepository,
            fileSyncRepository: fileSyncRepository,
            registrationRepository: registrationRepository
        )
        return (useCase, connectedDeviceSubject, lastDeviceIdSubject)
    }
}
