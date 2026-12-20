import Combine
@testable import GarminSyncIos

@MainActor
final class StubScanStateUseCase: ScanStateUseCaseProtocol {
    let bluetoothStateSubject = PassthroughSubject<BluetoothState, Never>()
    let isScanningSubject = PassthroughSubject<Bool, Never>()
    let discoveredDevicesSubject = PassthroughSubject<[GarminDevice], Never>()
    let connectedDeviceSubject = PassthroughSubject<GarminDevice?, Never>()
    let errorSubject = PassthroughSubject<GarminSyncError?, Never>()
    let hasLastKnownDeviceSubject = PassthroughSubject<Bool, Never>()

    func execute() -> ScanStateSnapshot {
        ScanStateSnapshot(
            bluetoothState: bluetoothStateSubject.eraseToAnyPublisher(),
            isScanning: isScanningSubject.eraseToAnyPublisher(),
            discoveredDevices: discoveredDevicesSubject.eraseToAnyPublisher(),
            connectedDevice: connectedDeviceSubject.eraseToAnyPublisher(),
            error: errorSubject.eraseToAnyPublisher(),
            hasLastKnownDevice: hasLastKnownDeviceSubject.eraseToAnyPublisher()
        )
    }
}
