import Foundation

// sourcery: AutoMockable
/// Device repository contract. State is exposed as async streams (thread-safe
/// yield from any thread) instead of Combine publishers; commands are `async`
/// and hop to the owning executor (the BLE delegate queue).
public protocol GarminDeviceRepository: AnyObject, Sendable {
    var bluetoothState: AsyncStream<BluetoothState> { get }
    var connectionState: AsyncStream<GarminConnectionState> { get }
    var isScanning: AsyncStream<Bool> { get }
    var discoveredDevices: AsyncStream<[GarminDevice]> { get }
    var connectedDevice: AsyncStream<GarminDevice?> { get }
    /// The current connected device, read synchronously (mutex-protected in
    /// the conforming repository). Used to link imported rows to the device
    /// the user is connected to right now.
    var currentConnectedDevice: GarminDevice? { get }
    var error: AsyncStream<GarminSyncError?> { get }
    var hasLastKnownDevice: AsyncStream<Bool> { get }
    /// The stepped pairing flow state, published alongside the coarse
    /// `connectionState` stream by the same queue-confined transitions.
    var pairingState: AsyncStream<GarminPairingState> { get }

    func startScanning() async
    func stopScanning() async
    func connect(to device: GarminDevice) async
    /// Device-list tap: enters the bond-ask phase of the stepped pairing
    /// flow without connecting. Pairing is mandatory on this explicit
    /// selection — there is no skip path.
    func startPairing(to device: GarminDevice) async
    /// The single "Pair" action of the bond-ask phase: proceeds to
    /// connecting and requests the BLE connection.
    func confirmPairing() async
    func disconnect() async
    func reconnectToLastDevice() async
}
