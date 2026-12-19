import Combine

@MainActor
protocol ScanStateUseCase {
    var bluetoothState: AnyPublisher<BluetoothState, Never> { get }
    var isScanning: AnyPublisher<Bool, Never> { get }
    var discoveredDevices: AnyPublisher<[GarminDevice], Never> { get }
    var errorMessage: AnyPublisher<String?, Never> { get }
}

@MainActor
struct ScanStateUseCaseImpl: ScanStateUseCase {
    private let repository: GarminDeviceRepository

    init(repository: GarminDeviceRepository) {
        self.repository = repository
    }

    var bluetoothState: AnyPublisher<BluetoothState, Never> {
        repository.bluetoothState
    }

    var isScanning: AnyPublisher<Bool, Never> {
        repository.isScanning
    }

    var discoveredDevices: AnyPublisher<[GarminDevice], Never> {
        repository.discoveredDevices
    }

    var errorMessage: AnyPublisher<String?, Never> {
        repository.errorMessage
    }
}
