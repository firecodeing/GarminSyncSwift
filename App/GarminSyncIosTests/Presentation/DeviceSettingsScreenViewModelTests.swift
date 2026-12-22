import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct DeviceSettingsScreenViewModelTests {
    @Test
    func connectionStateUpdatesFromStateUseCase() {
        let (sut, _, _, connectionStateSubject, _, _) = makeViewModel()

        connectionStateSubject.send(.reconnecting)

        #expect(sut.connectionState == .reconnecting)
    }

    @Test
    func connectedDeviceUpdatesFromStateUseCase() {
        let (sut, _, _, _, connectedDeviceSubject, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")

        connectedDeviceSubject.send(device)

        #expect(sut.connectedDevice == device)
    }

    @Test
    func batteryLevelUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, batteryLevelSubject) = makeViewModel()

        batteryLevelSubject.send(85)

        #expect(sut.batteryLevel == 85)
    }

    @Test
    func deviceNameFallsBackToUnknownWhenNoDevice() {
        let (sut, _, _, _, _, _) = makeViewModel()

        #expect(sut.deviceName == String(localized: "Unknown Device"))
    }

    @Test
    func deviceNameComesFromConnectedDevice() {
        let (sut, _, _, _, connectedDeviceSubject, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")

        connectedDeviceSubject.send(device)

        #expect(sut.deviceName == "Test Device")
        #expect(sut.deviceUUID == device.id.uuidString)
    }

    @Test
    func deviceUUIDIsDashWithoutDevice() {
        let (sut, _, _, _, _, _) = makeViewModel()

        #expect(sut.deviceUUID == "—")
    }

    @Test
    func connectionStatusMapsConnectionState() {
        let (sut, _, _, connectionStateSubject, _, _) = makeViewModel()

        connectionStateSubject.send(.connected)
        #expect(sut.connectionStatus == String(localized: "Connected"))

        connectionStateSubject.send(.reconnecting)
        #expect(sut.connectionStatus == String(localized: "Reconnecting…"))

        connectionStateSubject.send(.connecting)
        #expect(sut.connectionStatus == String(localized: "Connecting…"))

        connectionStateSubject.send(.disconnected)
        #expect(sut.connectionStatus == String(localized: "Disconnected"))
    }

    @Test
    func batteryTextFormatsLevel() {
        let (sut, _, _, _, _, batteryLevelSubject) = makeViewModel()

        #expect(sut.batteryText == "—")

        batteryLevelSubject.send(85)
        #expect(sut.batteryText == String(format: NSLocalizedString("%d%%", comment: ""), 85))
    }

    @Test
    func disconnectForwardsToUseCase() {
        let (sut, disconnectUseCase, _, _, _, _) = makeViewModel()

        sut.disconnect()

        #expect(disconnectUseCase.executeVoidCallsCount == 1)
    }

    @Test
    func forgetDeviceDisconnectsAndForgets() {
        let (sut, disconnectUseCase, forgetDeviceUseCase, _, _, _) = makeViewModel()

        sut.forgetDevice()

        #expect(disconnectUseCase.executeVoidCallsCount == 1)
        #expect(forgetDeviceUseCase.executeVoidCallsCount == 1)
    }

    private func makeViewModel() -> (
        DeviceSettingsScreenViewModel,
        DisconnectGarminDeviceUseCaseProtocolMock,
        ForgetDeviceUseCaseProtocolMock,
        PassthroughSubject<GarminConnectionState, Never>,
        PassthroughSubject<GarminDevice?, Never>,
        PassthroughSubject<Int?, Never>
    ) {
        let connectionStateSubject = PassthroughSubject<GarminConnectionState, Never>()
        let connectedDeviceSubject = PassthroughSubject<GarminDevice?, Never>()
        let errorSubject = PassthroughSubject<GarminSyncError?, Never>()
        let syncStateSubject = PassthroughSubject<GarminSyncState, Never>()
        let discoveredFilesSubject = PassthroughSubject<[GarminSyncFile], Never>()
        let downloadProgressSubject = PassthroughSubject<DownloadProgress?, Never>()
        let batteryLevelSubject = PassthroughSubject<Int?, Never>()
        let lastSyncDateSubject = PassthroughSubject<Date?, Never>()
        let stateUseCase = DashboardStateUseCaseProtocolMock()
        stateUseCase.executeDashboardStateSnapshotReturnValue = DashboardStateSnapshot(
            connectionState: connectionStateSubject.eraseToAnyPublisher(),
            connectedDevice: connectedDeviceSubject.eraseToAnyPublisher(),
            bluetoothState: PassthroughSubject<BluetoothState, Never>().eraseToAnyPublisher(),
            dataDeviceId: PassthroughSubject<String?, Never>().eraseToAnyPublisher(),
            error: errorSubject.eraseToAnyPublisher(),
            syncState: syncStateSubject.eraseToAnyPublisher(),
            discoveredFiles: discoveredFilesSubject.eraseToAnyPublisher(),
            downloadProgress: downloadProgressSubject.eraseToAnyPublisher(),
            batteryLevel: batteryLevelSubject.eraseToAnyPublisher(),
            lastSyncDate: lastSyncDateSubject.eraseToAnyPublisher()
        )
        let disconnectUseCase = DisconnectGarminDeviceUseCaseProtocolMock()
        let forgetDeviceUseCase = ForgetDeviceUseCaseProtocolMock()
        let sut = DeviceSettingsScreenViewModel(
            stateUseCase: stateUseCase,
            disconnectUseCase: disconnectUseCase,
            forgetDeviceUseCase: forgetDeviceUseCase
        )
        return (
            sut, disconnectUseCase, forgetDeviceUseCase,
            connectionStateSubject, connectedDeviceSubject, batteryLevelSubject
        )
    }
}
