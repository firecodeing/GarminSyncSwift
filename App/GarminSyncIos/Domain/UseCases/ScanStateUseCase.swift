import Foundation

struct ScanStateSnapshot {
    let bluetoothState: AsyncStream<BluetoothState>
    let isScanning: AsyncStream<Bool>
    let discoveredDevices: AsyncStream<[GarminDevice]>
    let connectedDevice: AsyncStream<GarminDevice?>
    let error: AsyncStream<GarminSyncError?>
    let hasLastKnownDevice: AsyncStream<Bool>
}

// sourcery: AutoMockable
protocol ScanStateUseCaseProtocol: Sendable {
    func execute() -> ScanStateSnapshot
}

// sourcery: AutoMockable
struct ScanStateUseCase: ScanStateUseCaseProtocol {
    private let repository: any GarminDeviceRepository

    init(repository: any GarminDeviceRepository) {
        self.repository = repository
    }

    func execute() -> ScanStateSnapshot {
        ScanStateSnapshot(
            bluetoothState: repository.bluetoothState,
            isScanning: repository.isScanning,
            discoveredDevices: repository.discoveredDevices,
            connectedDevice: repository.connectedDevice,
            error: repository.error,
            hasLastKnownDevice: repository.hasLastKnownDevice
        )
    }
}
