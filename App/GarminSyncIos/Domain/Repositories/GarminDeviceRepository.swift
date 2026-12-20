import Combine

// sourcery: AutoMockable
@MainActor
protocol GarminDeviceRepository: AnyObject {
    var bluetoothState: AnyPublisher<BluetoothState, Never> { get }
    var connectionState: AnyPublisher<GarminConnectionState, Never> { get }
    var isScanning: AnyPublisher<Bool, Never> { get }
    var discoveredDevices: AnyPublisher<[GarminDevice], Never> { get }
    var connectedDevice: AnyPublisher<GarminDevice?, Never> { get }
    var error: AnyPublisher<GarminSyncError?, Never> { get }
    var hasLastKnownDevice: AnyPublisher<Bool, Never> { get }

    func startScanning()
    func stopScanning()
    func connect(to device: GarminDevice)
    func disconnect()
    func reconnectToLastDevice()
}
