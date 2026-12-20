import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct ScanViewModelTests {
    @Test
    func startScanningForwardsToUseCase() {
        let (sut, _, startScanningUseCase, _, _) = makeViewModel()

        sut.startScanning()

        #expect(startScanningUseCase.executeCallCount == 1)
    }

    @Test
    func stopScanningForwardsToUseCase() {
        let (sut, _, _, stopScanningUseCase, _) = makeViewModel()

        sut.stopScanning()

        #expect(stopScanningUseCase.executeCallCount == 1)
    }

    @Test
    func connectForwardsToUseCase() {
        let (sut, _, _, _, connectUseCase) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "vívoactive 5", rssi: -50)

        sut.connect(to: device)

        #expect(connectUseCase.executeCallCount == 1)
        #expect(connectUseCase.executedWith == device)
    }

    @Test
    func bluetoothStateUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _, _) = makeViewModel()

        stateUseCase.bluetoothStateSubject.send(.poweredOn)

        #expect(sut.bluetoothState == .poweredOn)
    }

    @Test
    func isScanningUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _, _) = makeViewModel()

        stateUseCase.isScanningSubject.send(true)

        #expect(sut.isScanning)
    }

    @Test
    func discoveredDevicesUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _, _) = makeViewModel()
        let devices = [GarminDevice(id: UUID(), name: "vívoactive 5", rssi: -50)]

        stateUseCase.discoveredDevicesSubject.send(devices)

        #expect(sut.discoveredDevices == devices)
    }

    @Test
    func errorMessageUpdatesFromStateUseCaseAndDismissClears() {
        let (sut, stateUseCase, _, _, _) = makeViewModel()

        stateUseCase.errorSubject.send(.connectionFailed(deviceName: "Test Device"))
        #expect(sut.errorMessage == "Failed to connect to Test Device")

        sut.dismissError()
        #expect(sut.errorMessage == nil)
    }

    private func makeViewModel() -> (
        ScanViewModel, StubScanStateUseCase, StubStartScanningUseCase,
        StubStopScanningUseCase, StubConnectGarminDeviceUseCase
    ) {
        let stateUseCase = StubScanStateUseCase()
        let startScanningUseCase = StubStartScanningUseCase()
        let stopScanningUseCase = StubStopScanningUseCase()
        let connectUseCase = StubConnectGarminDeviceUseCase()
        let sut = ScanViewModel(
            stateUseCase: stateUseCase,
            startScanningUseCase: startScanningUseCase,
            stopScanningUseCase: stopScanningUseCase,
            connectUseCase: connectUseCase
        )
        return (sut, stateUseCase, startScanningUseCase, stopScanningUseCase, connectUseCase)
    }
}
