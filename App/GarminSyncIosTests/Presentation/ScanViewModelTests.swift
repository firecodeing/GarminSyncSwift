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
    func bluetoothStateUpdatesFromRepository() {
        let (sut, repository, _, _, _) = makeViewModel()

        repository.bluetoothStateSubject.send(.poweredOn)

        #expect(sut.bluetoothState == .poweredOn)
    }

    @Test
    func isScanningUpdatesFromRepository() {
        let (sut, repository, _, _, _) = makeViewModel()

        repository.isScanningSubject.send(true)

        #expect(sut.isScanning)
    }

    @Test
    func discoveredDevicesUpdatesFromRepository() {
        let (sut, repository, _, _, _) = makeViewModel()
        let devices = [GarminDevice(id: UUID(), name: "vívoactive 5", rssi: -50)]

        repository.discoveredDevicesSubject.send(devices)

        #expect(sut.discoveredDevices == devices)
    }

    @Test
    func errorMessageUpdatesFromRepositoryAndDismissClears() {
        let (sut, repository, _, _, _) = makeViewModel()

        repository.errorMessageSubject.send("Connection failed")
        #expect(sut.errorMessage == "Connection failed")

        sut.dismissError()
        #expect(sut.errorMessage == nil)
    }

    private func makeViewModel() -> (
        ScanViewModel, StubGarminDeviceRepository, StubStartScanningUseCase,
        StubStopScanningUseCase, StubConnectGarminDeviceUseCase
    ) {
        let repository = StubGarminDeviceRepository()
        let startScanningUseCase = StubStartScanningUseCase()
        let stopScanningUseCase = StubStopScanningUseCase()
        let connectUseCase = StubConnectGarminDeviceUseCase()
        let sut = ScanViewModel(
            repository: repository,
            startScanningUseCase: startScanningUseCase,
            stopScanningUseCase: stopScanningUseCase,
            connectUseCase: connectUseCase
        )
        return (sut, repository, startScanningUseCase, stopScanningUseCase, connectUseCase)
    }
}
