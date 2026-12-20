import Combine
@testable import GarminSyncIos

@MainActor
final class StubScanStateUseCase: ScanStateUseCaseProtocol {
    let bluetoothStateSubject = PassthroughSubject<BluetoothState, Never>()
    let isScanningSubject = PassthroughSubject<Bool, Never>()
    let discoveredDevicesSubject = PassthroughSubject<[GarminDevice], Never>()
    let errorSubject = PassthroughSubject<GarminSyncError?, Never>()

    func execute() -> ScanStateSnapshot {
        ScanStateSnapshot(
            bluetoothState: bluetoothStateSubject.eraseToAnyPublisher(),
            isScanning: isScanningSubject.eraseToAnyPublisher(),
            discoveredDevices: discoveredDevicesSubject.eraseToAnyPublisher(),
            error: errorSubject.eraseToAnyPublisher()
        )
    }
}
