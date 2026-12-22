import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct ScanScreenViewModelTests {
    @Test
    func startScanningForwardsToUseCase() {
        let (sut, _, startScanningUseCase, _, _, _, _, _, _, _, _, _) = makeViewModel()

        sut.startScanning()

        #expect(startScanningUseCase.executeVoidCallsCount == 1)
    }

    @Test
    func stopScanningForwardsToUseCase() {
        let (sut, _, _, stopScanningUseCase, _, _, _, _, _, _, _, _) = makeViewModel()

        sut.stopScanning()

        #expect(stopScanningUseCase.executeVoidCallsCount == 1)
    }

    @Test
    func connectForwardsToUseCase() {
        let (sut, _, _, _, connectUseCase, _, _, _, _, _, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device", rssi: -50)

        sut.connect(to: device)

        #expect(connectUseCase.executeToDeviceGarminDeviceVoidCallsCount == 1)
        #expect(connectUseCase.executeToDeviceGarminDeviceVoidReceivedDevice == device)
    }

    @Test
    func reconnectToLastDeviceForwardsToUseCase() {
        let (sut, _, _, _, _, reconnectUseCase, _, _, _, _, _, _) = makeViewModel()

        sut.reconnectToLastDevice()

        #expect(reconnectUseCase.executeVoidCallsCount == 1)
    }

    @Test
    func bluetoothStateUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, _, bluetoothStateSubject, _, _, _, _, _) = makeViewModel()

        bluetoothStateSubject.send(.poweredOn)

        #expect(sut.bluetoothState == .poweredOn)
    }

    @Test
    func isScanningUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, _, _, isScanningSubject, _, _, _, _) = makeViewModel()

        isScanningSubject.send(true)

        #expect(sut.isScanning)
    }

    @Test
    func discoveredDevicesUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, _, _, _, discoveredDevicesSubject, _, _, _) = makeViewModel()
        let devices = [GarminDevice(id: UUID(), name: "Test Device", rssi: -50)]

        discoveredDevicesSubject.send(devices)

        #expect(sut.discoveredDevices == devices)
    }

    @Test
    func hasLastKnownDeviceUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, _, _, _, _, _, _, hasLastKnownDeviceSubject) = makeViewModel()

        hasLastKnownDeviceSubject.send(true)

        #expect(sut.hasLastKnownDevice)
    }

    @Test
    func connectedDeviceUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, _, _, _, _, connectedDeviceSubject, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device", rssi: -50)

        connectedDeviceSubject.send(device)
        #expect(sut.connectedDevice == device)

        connectedDeviceSubject.send(nil)
        #expect(sut.connectedDevice == nil)
    }

    @Test
    func errorMessageUpdatesFromStateUseCaseAndDismissClears() {
        let (sut, _, _, _, _, _, _, _, _, _, errorSubject, _) = makeViewModel()

        errorSubject.send(.connectionFailed(deviceName: "Test Device"))
        #expect(sut.errorMessage == "Failed to connect to Test Device")

        sut.dismissError()
        #expect(sut.errorMessage == nil)
    }

    @Test
    func bluetoothPowerOnAutoStartsScanningWhenScreenIsActive() {
        let (sut, _, startScanningUseCase, _, _, _, bluetoothStateSubject, _, _, _, _, _) = makeViewModel()

        sut.appear()
        bluetoothStateSubject.send(.poweredOn)

        #expect(startScanningUseCase.executeVoidCallsCount == 1)
    }

    @Test
    func bluetoothPowerOnDoesNotStartScanningWhenScreenIsInactive() {
        let (sut, _, startScanningUseCase, _, _, _, bluetoothStateSubject, _, _, _, _, _) = makeViewModel()

        bluetoothStateSubject.send(.poweredOn)

        #expect(startScanningUseCase.executeVoidCallsCount == 0)
    }

    @Test
    func connectionDropRestartsScanningWhenScreenIsActive() {
        let (sut, _, startScanningUseCase, _, _, _, _, _, _, connectedDeviceSubject, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device", rssi: -50)

        sut.appear()
        connectedDeviceSubject.send(device)
        connectedDeviceSubject.send(nil)

        #expect(startScanningUseCase.executeVoidCallsCount == 1)
    }

    @Test
    func disappearStopsScanning() {
        let (sut, _, _, stopScanningUseCase, _, _, _, isScanningSubject, _, _, _, _) = makeViewModel()

        sut.appear()
        isScanningSubject.send(true)
        sut.disappear()

        #expect(stopScanningUseCase.executeVoidCallsCount == 1)
    }

    @Test
    func disappearReconnectsToLastDeviceWhenScanWasRunningWithoutConnection() {
        let (
            sut, _, _, _, _, reconnectUseCase, _, isScanningSubject, _, _,
            _,
            hasLastKnownDeviceSubject
        ) = makeViewModel()

        sut.appear()
        isScanningSubject.send(true)
        hasLastKnownDeviceSubject.send(true)
        sut.disappear()

        #expect(reconnectUseCase.executeVoidCallsCount == 1)
    }

    @Test
    func disappearDoesNotReconnectWhenDeviceIsConnected() {
        let (
            sut, _, _, _, _, reconnectUseCase, _, isScanningSubject, _, connectedDeviceSubject,
            _,
            hasLastKnownDeviceSubject
        ) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device", rssi: -50)

        sut.appear()
        isScanningSubject.send(true)
        hasLastKnownDeviceSubject.send(true)
        connectedDeviceSubject.send(device)
        sut.disappear()

        #expect(reconnectUseCase.executeVoidCallsCount == 0)
    }

    private func makeViewModel() -> (
        ScanScreenViewModel, ScanStateUseCaseProtocolMock, StartScanningUseCaseProtocolMock,
        StopScanningUseCaseProtocolMock, ConnectGarminDeviceUseCaseProtocolMock,
        ReconnectLastDeviceUseCaseProtocolMock,
        PassthroughSubject<BluetoothState, Never>, PassthroughSubject<Bool, Never>,
        PassthroughSubject<[GarminDevice], Never>, PassthroughSubject<GarminDevice?, Never>,
        PassthroughSubject<GarminSyncError?, Never>, PassthroughSubject<Bool, Never>
    ) {
        let bluetoothStateSubject = PassthroughSubject<BluetoothState, Never>()
        let isScanningSubject = PassthroughSubject<Bool, Never>()
        let discoveredDevicesSubject = PassthroughSubject<[GarminDevice], Never>()
        let connectedDeviceSubject = PassthroughSubject<GarminDevice?, Never>()
        let errorSubject = PassthroughSubject<GarminSyncError?, Never>()
        let hasLastKnownDeviceSubject = PassthroughSubject<Bool, Never>()
        let stateUseCase = ScanStateUseCaseProtocolMock()
        stateUseCase.executeScanStateSnapshotReturnValue = ScanStateSnapshot(
            bluetoothState: bluetoothStateSubject.eraseToAnyPublisher(),
            isScanning: isScanningSubject.eraseToAnyPublisher(),
            discoveredDevices: discoveredDevicesSubject.eraseToAnyPublisher(),
            connectedDevice: connectedDeviceSubject.eraseToAnyPublisher(),
            error: errorSubject.eraseToAnyPublisher(),
            hasLastKnownDevice: hasLastKnownDeviceSubject.eraseToAnyPublisher()
        )
        let startScanningUseCase = StartScanningUseCaseProtocolMock()
        let stopScanningUseCase = StopScanningUseCaseProtocolMock()
        let connectUseCase = ConnectGarminDeviceUseCaseProtocolMock()
        let reconnectUseCase = ReconnectLastDeviceUseCaseProtocolMock()
        let sut = ScanScreenViewModel(
            stateUseCase: stateUseCase,
            startScanningUseCase: startScanningUseCase,
            stopScanningUseCase: stopScanningUseCase,
            connectUseCase: connectUseCase,
            reconnectLastDeviceUseCase: reconnectUseCase
        )
        return (
            sut, stateUseCase, startScanningUseCase, stopScanningUseCase, connectUseCase, reconnectUseCase,
            bluetoothStateSubject, isScanningSubject, discoveredDevicesSubject,
            connectedDeviceSubject, errorSubject, hasLastKnownDeviceSubject
        )
    }
}
