import Combine

struct ScanStateSnapshot {
    let bluetoothState: AnyPublisher<BluetoothState, Never>
    let isScanning: AnyPublisher<Bool, Never>
    let discoveredDevices: AnyPublisher<[GarminDevice], Never>
    let errorMessage: AnyPublisher<String?, Never>
}

@MainActor
protocol ScanStateUseCaseProtocol {
    func execute() -> ScanStateSnapshot
}

@MainActor
struct ScanStateUsecase: ScanStateUseCaseProtocol {
    private let repository: GarminDeviceRepository

    init(repository: GarminDeviceRepository) {
        self.repository = repository
    }

    func execute() -> ScanStateSnapshot {
        ScanStateSnapshot(
            bluetoothState: repository.bluetoothState,
            isScanning: repository.isScanning,
            discoveredDevices: repository.discoveredDevices,
            errorMessage: repository.errorMessage
        )
    }
}
