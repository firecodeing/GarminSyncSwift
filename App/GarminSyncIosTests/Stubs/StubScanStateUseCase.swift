import Combine
@testable import GarminSyncIos

@MainActor
final class StubScanStateUseCase: ScanStateUseCaseProtocol {
    let bluetoothStateSubject = PassthroughSubject<BluetoothState, Never>()
    let isScanningSubject = PassthroughSubject<Bool, Never>()
    let discoveredDevicesSubject = PassthroughSubject<[GarminDevice], Never>()
    let errorMessageSubject = PassthroughSubject<String?, Never>()

    func execute() -> ScanStateSnapshot {
        ScanStateSnapshot(
            bluetoothState: bluetoothStateSubject.eraseToAnyPublisher(),
            isScanning: isScanningSubject.eraseToAnyPublisher(),
            discoveredDevices: discoveredDevicesSubject.eraseToAnyPublisher(),
            errorMessage: errorMessageSubject.eraseToAnyPublisher()
        )
    }
}
