import BLEKit
import CoreBluetooth
import Foundation
import GarminCore
import Synchronization

/// Device repository backed by the BLE central.
///
/// Not Main-actor-isolated: all mutable state is single-writer confined to
/// the BLE delegate queue (``GarminBLECentral/delegateQueue``) — central
/// delegate callbacks arrive there and commands hop onto it. State changes
/// are published through async streams (thread-safe yield from any thread);
/// GFDI packets keep arriving synchronously through the ``onGFIDPacket``
/// callback on the BLE queue — no stream, no task in the packet path.
///
/// `@unchecked Sendable` with a documented safety invariant: every piece of
/// mutable state is either confined to the BLE delegate queue (`central`,
/// `lastKnownDeviceId`, the delegate-callback bodies) or guarded by
/// `syncMutex` / the `StreamState` mutexes; the queue-confined communicator
/// is only ever touched on that queue. Removal plan: once the communicator
/// and central types are `Sendable`, the annotation can be dropped.
final class BLEGarminRepository: GarminDeviceRepository, @unchecked Sendable {
    /// Multicasts a queue-confined state value to async-stream subscribers.
    ///
    /// All writes happen on the BLE delegate queue (single writer);
    /// subscriber registration happens on arbitrary threads, so the current
    /// value and the continuation registry are guarded by a mutex. Each new
    /// subscriber immediately receives the current value, like the replaced
    /// `CurrentValueSubject`. Yields are thread-safe; a yield after the
    /// stream is cancelled is a no-op.
    private final class StreamState<Value: Sendable> {
        private struct Registry {
            var current: Value
            var continuations: [UUID: AsyncStream<Value>.Continuation] = [:]
        }

        private let mutex: Mutex<Registry>

        init(_ current: Value) {
            mutex = Mutex(Registry(current: current))
        }

        var value: Value {
            get { mutex.withLock { $0.current } }
            set {
                mutex.withLock {
                    $0.current = newValue
                    for continuation in $0.continuations.values {
                        continuation.yield(newValue)
                    }
                }
            }
        }

        var stream: AsyncStream<Value> {
            AsyncStream { continuation in
                mutex.withLock {
                    $0.continuations[UUID()] = continuation
                    continuation.yield($0.current)
                }
            }
        }
    }

    private let bluetoothStateStorage = StreamState<BluetoothState>(.unknown)
    private let connectionStateStorage = StreamState<GarminConnectionState>(.disconnected)
    private let isScanningStorage = StreamState<Bool>(false)
    private let discoveredDevicesStorage = StreamState<[GarminDevice]>([])
    private let connectedDeviceStorage = StreamState<GarminDevice?>(nil)
    private let errorStorage = StreamState<GarminSyncError?>(nil)
    private let hasLastKnownDeviceStorage = StreamState<Bool>(false)

    var bluetoothState: AsyncStream<BluetoothState> { bluetoothStateStorage.stream }
    var connectionState: AsyncStream<GarminConnectionState> { connectionStateStorage.stream }
    var isScanning: AsyncStream<Bool> { isScanningStorage.stream }
    var discoveredDevices: AsyncStream<[GarminDevice]> { discoveredDevicesStorage.stream }
    var connectedDevice: AsyncStream<GarminDevice?> { connectedDeviceStorage.stream }
    /// The current connected device, read synchronously (mutex-protected).
    /// The queue-confined services use it for per-device persistence records.
    var currentConnectedDevice: GarminDevice? { connectedDeviceStorage.value }
    var error: AsyncStream<GarminSyncError?> { errorStorage.stream }
    var hasLastKnownDevice: AsyncStream<Bool> { hasLastKnownDeviceStorage.stream }

    var central: GarminBLECentral?
    private var lastKnownDeviceId: UUID?

    /// Called when the GFDI service handle is (re)registered on the current
    /// communicator, once per connection. Wired whenever the communicator is
    /// assigned; the owner (the file sync service) sends the GFDI-ready
    /// initialization messages from it.
    ///
    /// Set from the Main actor and invoked on the BLE delegate queue, so
    /// access is mutex-protected; the callback is invoked outside the lock.
    /// The closure is `@Sendable`: it is stored in mutex-protected state
    /// that is shared across executor boundaries.
    var onGFDIReady: (@Sendable () -> Void)? {
        get { syncMutex.withLock { $0.onGFDIReady } }
        set {
            let value = newValue
            syncMutex.withLock { $0.onGFDIReady = value }
        }
    }

    /// GFDI packets arrive synchronously on the BLE delegate queue through
    /// this callback (no stream, no task in the packet path). Set from the
    /// Main actor, invoked on the BLE queue: mutex-protected storage,
    /// invoked outside the lock. `@Sendable` for the same reason as
    /// ``onGFDIReady``.
    var onGFIDPacket: (@Sendable ([UInt8]) -> Void)? {
        get { syncMutex.withLock { $0.onGFIDPacket } }
        set {
            let value = newValue
            syncMutex.withLock { $0.onGFIDPacket = value }
        }
    }

    /// `@unchecked Sendable` box for the queue-confined communicator
    /// reference, following the `WeakEngineBox` pattern in the sync service:
    /// the box is only touched under `syncMutex`, and the communicator it
    /// holds is only used on the BLE delegate queue. Removal plan: once
    /// `CommunicatorV2` is `Sendable`, store it directly.
    private final class CommunicatorBox: @unchecked Sendable {
        var value: CommunicatorV2?

        init(_ value: CommunicatorV2?) {
            self.value = value
        }
    }

    /// State shared across the Main actor and the BLE delegate queue
    /// (wired by the sync and live-metrics services, mutated by central
    /// delegate callbacks): mutex-protected. The communicator itself stays
    /// queue-confined; only the reference crosses threads here.
    ///
    /// `@unchecked Sendable` with a documented safety invariant: every
    /// access goes through `syncMutex`, and the boxed communicator and the
    /// callbacks are only *used* on the BLE delegate queue.
    private final class SynchronizedState: @unchecked Sendable {
        var communicator: CommunicatorBox?
        var onGFDIReady: (@Sendable () -> Void)?
        var onGFIDPacket: (@Sendable ([UInt8]) -> Void)?
    }

    private let syncMutex = Mutex(SynchronizedState())

    var communicator: CommunicatorV2? {
        get { syncMutex.withLock { $0.communicator?.value } }
        set {
            let value = CommunicatorBox(newValue)
            syncMutex.withLock { $0.communicator = value }
            newValue?.onGFDIReady = { [weak self] in
                self?.onGFDIReady?()
            }
        }
    }

    init(createCentral: Bool = true) {
        if createCentral {
            central = GarminBLECentral(delegate: self, onGFDIPacket: { [weak self] packet in
                self?.onGFIDPacket?(packet)
            })
        }
    }

    /// Runs `work` on the BLE delegate queue and resumes the awaiting task
    /// once the work has run. The continuation is resumed exactly once.
    /// `DispatchWorkItem` keeps the hop out of `@Sendable` closure-capture
    /// checking: the queue-confined repository is deliberately not
    /// `@unchecked Sendable` (guardrail 3).
    private func hopToBLEQueue(_ work: @escaping () -> Void) async {
        guard let central else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let item = DispatchWorkItem {
                work()
                continuation.resume()
            }
            central.delegateQueue.async(execute: item)
        }
    }

    func startScanning() async {
        await hopToBLEQueue(startScanningOnQueue)
    }

    func stopScanning() async {
        await hopToBLEQueue(stopScanningOnQueue)
    }

    func connect(to device: GarminDevice) async {
        await hopToBLEQueue {
            self.stopScanningOnQueue()
            self.errorStorage.value = nil
            self.connectionStateStorage.value = .connecting
            self.central?.connect(DiscoveredGarminDevice(identifier: device.id, name: device.name, rssi: device.rssi))
        }
    }

    func disconnect() async {
        await hopToBLEQueue {
            guard let device = self.connectedDeviceStorage.value else {
                self.connectedDeviceStorage.value = nil
                self.connectionStateStorage.value = .disconnected
                self.communicator = nil
                return
            }
            self.central?.disconnect(DiscoveredGarminDevice(
                identifier: device.id,
                name: device.name,
                rssi: device.rssi
            ))
        }
    }

    func reconnectToLastDevice() async {
        await hopToBLEQueue {
            guard let id = self.lastKnownDeviceId else { return }
            self.connectionStateStorage.value = .connecting
            self.central?.connect(withIdentifier: id)
        }
    }

    static func bluetoothState(from state: CBManagerState) -> BluetoothState {
        switch state {
        case .unknown:
            return .unknown
        case .resetting:
            return .resetting
        case .unsupported:
            return .unsupported
        case .unauthorized:
            return .unauthorized
        case .poweredOff:
            return .poweredOff
        case .poweredOn:
            return .poweredOn
        @unknown default:
            return .unknown
        }
    }

    // Below: BLE-queue-confined state transitions. Delegate callbacks and
    // command bodies all run on the BLE delegate queue.

    private func startScanningOnQueue() {
        guard bluetoothStateStorage.value == .poweredOn, connectedDeviceStorage.value == nil else { return }
        discoveredDevicesStorage.value = []
        central?.scan()
        isScanningStorage.value = true
    }

    private func stopScanningOnQueue() {
        central?.stopScan()
        isScanningStorage.value = false
    }

    private func adoptConnectedDevice(from central: GarminBLECentral) {
        guard connectedDeviceStorage.value == nil else { return }
        guard let device = central.connectedDevices().first else { return }
        central.stopScan()
        isScanningStorage.value = false
        connectedDeviceStorage.value = GarminDevice(id: device.identifier, name: device.name, rssi: device.rssi)
        connectionStateStorage.value = .connecting
        central.connect(device)
    }
}

extension BLEGarminRepository: GarminBLECentralDelegate {
    func garminCentral(_ central: GarminBLECentral, didUpdateState state: CBManagerState) {
        bluetoothStateStorage.value = Self.bluetoothState(from: state)
        if state == .poweredOn {
            adoptConnectedDevice(from: central)
        } else {
            isScanningStorage.value = false
            discoveredDevicesStorage.value = []
            connectedDeviceStorage.value = nil
            connectionStateStorage.value = .disconnected
            communicator = nil
        }
    }

    func garminCentral(_ central: GarminBLECentral, didDiscover device: DiscoveredGarminDevice) {
        var devices = discoveredDevicesStorage.value
        guard !devices.contains(where: { $0.id == device.identifier }) else { return }
        devices.append(GarminDevice(id: device.identifier, name: device.name, rssi: device.rssi))
        discoveredDevicesStorage.value = devices
    }

    func garminCentral(_ central: GarminBLECentral, didConnect connection: GarminPeripheralConnection) {
        lastKnownDeviceId = connection.identifier
        hasLastKnownDeviceStorage.value = true
        isScanningStorage.value = false
        connectedDeviceStorage.value = GarminDevice(id: connection.identifier, name: connection.name)
        connectionStateStorage.value = .connected
        errorStorage.value = nil
        communicator = connection.communicator
    }

    func garminCentral(
        _ central: GarminBLECentral,
        didDisconnect connection: GarminPeripheralConnection,
        willAttemptReconnect: Bool
    ) {
        connectedDeviceStorage.value = nil
        communicator = nil
        connectionStateStorage.value = .disconnected
    }

    func garminCentral(
        _ central: GarminBLECentral,
        didFailToConnect device: DiscoveredGarminDevice,
        error: (any Error)?
    ) {
        connectedDeviceStorage.value = nil
        connectionStateStorage.value = .disconnected
        errorStorage.value = .connectionFailed(deviceName: device.name)
    }
}
