import Combine

struct ScanStateSnapshot {
    let bluetoothState: AnyPublisher<BluetoothState, Never>
    let isScanning: AnyPublisher<Bool, Never>
    let discoveredDevices: AnyPublisher<[GarminDevice], Never>
    let connectedDevice: AnyPublisher<GarminDevice?, Never>
    let error: AnyPublisher<GarminSyncError?, Never>
    let hasLastKnownDevice: AnyPublisher<Bool, Never>
}

// sourcery: AutoMockable
@MainActor
protocol ScanStateUseCaseProtocol {
    func execute() -> ScanStateSnapshot
}

// sourcery: AutoMockable
@MainActor
struct ScanStateUseCase: ScanStateUseCaseProtocol {
    private let repository: GarminDeviceRepository

    init(repository: GarminDeviceRepository) {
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
