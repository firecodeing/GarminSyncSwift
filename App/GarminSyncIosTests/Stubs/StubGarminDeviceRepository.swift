import Combine
@testable import GarminSyncIos

@MainActor
final class StubGarminDeviceRepository: GarminDeviceRepository {
    var startScanningCallCount = 0
    var stopScanningCallCount = 0
    var connectCallCount = 0
    var disconnectCallCount = 0
    var reconnectToLastDeviceCallCount = 0
    var connectedTo: GarminDevice?

    let bluetoothStateSubject = PassthroughSubject<BluetoothState, Never>()
    let connectionStateSubject = PassthroughSubject<GarminConnectionState, Never>()
    let isScanningSubject = PassthroughSubject<Bool, Never>()
    let discoveredDevicesSubject = PassthroughSubject<[GarminDevice], Never>()
    let connectedDeviceSubject = PassthroughSubject<GarminDevice?, Never>()
    let errorSubject = PassthroughSubject<GarminSyncError?, Never>()
    let hasLastKnownDeviceSubject = PassthroughSubject<Bool, Never>()

    var bluetoothState: AnyPublisher<BluetoothState, Never> {
        bluetoothStateSubject.eraseToAnyPublisher()
    }

    var connectionState: AnyPublisher<GarminConnectionState, Never> {
        connectionStateSubject.eraseToAnyPublisher()
    }

    var isScanning: AnyPublisher<Bool, Never> {
        isScanningSubject.eraseToAnyPublisher()
    }

    var discoveredDevices: AnyPublisher<[GarminDevice], Never> {
        discoveredDevicesSubject.eraseToAnyPublisher()
    }

    var connectedDevice: AnyPublisher<GarminDevice?, Never> {
        connectedDeviceSubject.eraseToAnyPublisher()
    }

    var error: AnyPublisher<GarminSyncError?, Never> {
        errorSubject.eraseToAnyPublisher()
    }

    var hasLastKnownDevice: AnyPublisher<Bool, Never> {
        hasLastKnownDeviceSubject.eraseToAnyPublisher()
    }

    func startScanning() {
        startScanningCallCount += 1
    }

    func stopScanning() {
        stopScanningCallCount += 1
    }

    func connect(to device: GarminDevice) {
        connectCallCount += 1
        connectedTo = device
    }

    func disconnect() {
        disconnectCallCount += 1
    }

    func reconnectToLastDevice() {
        reconnectToLastDeviceCallCount += 1
    }
}
