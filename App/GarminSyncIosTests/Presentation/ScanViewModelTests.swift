import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct ScanViewModelTests {
    @Test
    func startScanningForwardsToUseCase() {
        let (sut, _, startScanningUseCase, _, _, _) = makeViewModel()

        sut.startScanning()

        #expect(startScanningUseCase.executeCallCount == 1)
    }

    @Test
    func stopScanningForwardsToUseCase() {
        let (sut, _, _, stopScanningUseCase, _, _) = makeViewModel()

        sut.stopScanning()

        #expect(stopScanningUseCase.executeCallCount == 1)
    }

    @Test
    func connectForwardsToUseCase() {
        let (sut, _, _, _, connectUseCase, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "vívoactive 5", rssi: -50)

        sut.connect(to: device)

        #expect(connectUseCase.executeCallCount == 1)
        #expect(connectUseCase.executedWith == device)
    }

    @Test
    func reconnectToLastDeviceForwardsToUseCase() {
        let (sut, _, _, _, _, reconnectUseCase) = makeViewModel()

        sut.reconnectToLastDevice()

        #expect(reconnectUseCase.executeVoidCallsCount == 1)
    }

    @Test
    func bluetoothStateUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _, _, _) = makeViewModel()

        stateUseCase.bluetoothStateSubject.send(.poweredOn)

        #expect(sut.bluetoothState == .poweredOn)
    }

    @Test
    func isScanningUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _, _, _) = makeViewModel()

        stateUseCase.isScanningSubject.send(true)

        #expect(sut.isScanning)
    }

    @Test
    func discoveredDevicesUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _, _, _) = makeViewModel()
        let devices = [GarminDevice(id: UUID(), name: "vívoactive 5", rssi: -50)]

        stateUseCase.discoveredDevicesSubject.send(devices)

        #expect(sut.discoveredDevices == devices)
    }

    @Test
    func hasLastKnownDeviceUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _, _, _) = makeViewModel()

        stateUseCase.hasLastKnownDeviceSubject.send(true)

        #expect(sut.hasLastKnownDevice)
    }

    @Test
    func connectedDeviceUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "vívoactive 5", rssi: -50)

        stateUseCase.connectedDeviceSubject.send(device)
        #expect(sut.connectedDevice == device)

        stateUseCase.connectedDeviceSubject.send(nil)
        #expect(sut.connectedDevice == nil)
    }

    @Test
    func errorMessageUpdatesFromStateUseCaseAndDismissClears() {
        let (sut, stateUseCase, _, _, _, _) = makeViewModel()

        stateUseCase.errorSubject.send(.connectionFailed(deviceName: "Test Device"))
        #expect(sut.errorMessage == "Failed to connect to Test Device")

        sut.dismissError()
        #expect(sut.errorMessage == nil)
    }

    private func makeViewModel() -> (
        ScanViewModel, StubScanStateUseCase, StubStartScanningUseCase,
        StubStopScanningUseCase, StubConnectGarminDeviceUseCase, ReconnectLastDeviceUseCaseProtocolMock
    ) {
        let stateUseCase = StubScanStateUseCase()
        let startScanningUseCase = StubStartScanningUseCase()
        let stopScanningUseCase = StubStopScanningUseCase()
        let connectUseCase = StubConnectGarminDeviceUseCase()
        let reconnectUseCase = ReconnectLastDeviceUseCaseProtocolMock()
        let sut = ScanViewModel(
            stateUseCase: stateUseCase,
            startScanningUseCase: startScanningUseCase,
            stopScanningUseCase: stopScanningUseCase,
            connectUseCase: connectUseCase,
            reconnectLastDeviceUseCase: reconnectUseCase
        )
        return (sut, stateUseCase, startScanningUseCase, stopScanningUseCase, connectUseCase, reconnectUseCase)
    }
}
