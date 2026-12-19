import Combine
@testable import GarminSyncIos

@MainActor
final class StubScanStateUseCase: ScanStateUseCase {
    let bluetoothStateSubject = PassthroughSubject<BluetoothState, Never>()
    let isScanningSubject = PassthroughSubject<Bool, Never>()
    let discoveredDevicesSubject = PassthroughSubject<[GarminDevice], Never>()
    let errorMessageSubject = PassthroughSubject<String?, Never>()

    var bluetoothState: AnyPublisher<BluetoothState, Never> {
        bluetoothStateSubject.eraseToAnyPublisher()
    }

    var isScanning: AnyPublisher<Bool, Never> {
        isScanningSubject.eraseToAnyPublisher()
    }

    var discoveredDevices: AnyPublisher<[GarminDevice], Never> {
        discoveredDevicesSubject.eraseToAnyPublisher()
    }

    var errorMessage: AnyPublisher<String?, Never> {
        errorMessageSubject.eraseToAnyPublisher()
    }
}
