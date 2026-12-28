import CoreBluetooth
import Domain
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
/// The connection state machine reports `.pairing` at BLE `didConnect`
/// (the watch pair request is pending and the GFDI handle is not yet
/// registered) and `.connected` only from the GFDI-ready hook, once the
/// GFDI service handle is registered on the current communicator.
///
/// Alongside the coarse `connectionState`, the stepped `pairingState`
/// stream (Bond → Connect → Initialize) is driven by the same
/// queue-confined transitions: the explicit device-list flow goes through
/// askBond → connecting → initializing (pairing is mandatory there), while
/// the direct paths seed bond=skipped. Both streams never disagree.
///
/// `@unchecked Sendable` with a documented safety invariant: every piece of
/// mutable state is either confined to the BLE delegate queue (`central`,
/// `lastKnownDeviceId`, the delegate-callback bodies) or guarded by
/// `syncMutex` / the `StreamState` mutexes; the queue-confined communicator
/// is only ever touched on that queue. Removal plan: once the communicator
/// and central types are `Sendable`, the annotation can be dropped.
public final class BLEGarminRepository: GarminDeviceRepository, @unchecked Sendable {
    private let logger = SyncLogger(category: "ble")
    private let bluetoothStateStorage = StreamState<BluetoothState>(.unknown)
    private let connectionStateStorage = StreamState<GarminConnectionState>(.disconnected)
    private let isScanningStorage = StreamState<Bool>(false)
    private let discoveredDevicesStorage = StreamState<[GarminDevice]>([])
    private let connectedDeviceStorage = StreamState<GarminDevice?>(nil)
    private let errorStorage = StreamState<GarminSyncError?>(nil)
    private let hasLastKnownDeviceStorage = StreamState<Bool>(false)
    private let pairingStateStorage = StreamState<GarminPairingState>(GarminPairingState())

    /// How long the repository waits for GFDI ready after the BLE link comes
    /// up before publishing a pairing timeout and disconnecting. Re-scoped
    /// to the Initialize step: armed when entering `initializing` (didConnect)
    /// and cancelled on every exit from it. No timeout during `askBond`
    /// (user-paced) or `connecting` (the OS BLE connect timeout reports via
    /// `didFailToConnect`).
    private static let pairingTimeoutInterval: TimeInterval = 60

    public var bluetoothState: AsyncStream<BluetoothState> { bluetoothStateStorage.stream }
    public var connectionState: AsyncStream<GarminConnectionState> { connectionStateStorage.stream }
    public var isScanning: AsyncStream<Bool> { isScanningStorage.stream }
    public var discoveredDevices: AsyncStream<[GarminDevice]> { discoveredDevicesStorage.stream }
    public var connectedDevice: AsyncStream<GarminDevice?> { connectedDeviceStorage.stream }
    /// The current connected device, read synchronously (mutex-protected).
    /// The queue-confined services use it for per-device persistence records.
    public var currentConnectedDevice: GarminDevice? { connectedDeviceStorage.value }
    public var error: AsyncStream<GarminSyncError?> { errorStorage.stream }
    public var hasLastKnownDevice: AsyncStream<Bool> { hasLastKnownDeviceStorage.stream }
    public var pairingState: AsyncStream<GarminPairingState> { pairingStateStorage.stream }

    public var central: GarminBLECentral?
    private var lastKnownDeviceId: UUID?

    /// Whether Bluetooth power-on may automatically adopt an OS-connected
    /// watch. Wired to the registration state by the app: a fresh install
    /// (no registered device) must show the setup flow and wait for the
    /// user to explicitly select and pair the watch, so auto-connect is
    /// disabled until a device is registered. Invoked on the BLE delegate
    /// queue; the closure must be thread-safe.
    private let shouldAutoConnect: @Sendable () -> Bool

    /// The pending pairing-timeout work item, armed when the repository
    /// enters `.pairing` and cancelled on every exit from it.
    /// BLE-queue-confined like the other delegate-callback state.
    private var pairingTimeoutWorkItem: DispatchWorkItem?

    /// The identifier of the connect attempt currently in flight while
    /// `.connecting` — set by `connect(to:)`, `reconnectToLastDevice`, and
    /// `adoptConnectedDevice`, cleared when the attempt resolves. `disconnect()`
    /// uses it to cancel the in-flight attempt when no connected device
    /// exists yet. BLE-queue-confined.
    private var pendingConnectIdentifier: UUID?

    /// Identifiers of connect attempts the user cancelled while
    /// `.connecting`. A late `didConnect` for one of them must drop the
    /// link immediately instead of re-entering `.pairing`. BLE-queue-confined.
    private var cancelledConnectIdentifiers: Set<UUID> = []

    /// The device the explicit pairing flow is asking about (`askBond`)
    /// or connecting to (`connecting`) — set by `startPairing`/`confirmPairing`,
    /// cleared when the attempt resolves or the flow resets. BLE-queue-confined.
    private var pendingPairingDevice: GarminDevice?

    /// Called when the GFDI service handle is (re)registered on the current
    /// communicator, once per connection. Wired whenever the communicator is
    /// assigned; the owner (the file sync service) sends the GFDI-ready
    /// initialization messages from it.
    ///
    /// Set from the Main actor and invoked on the BLE delegate queue, so
    /// access is mutex-protected; the callback is invoked outside the lock.
    /// The closure is `@Sendable`: it is stored in mutex-protected state
    /// that is shared across executor boundaries.
    public var onGFDIReady: (@Sendable () -> Void)? {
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
    public var onGFIDPacket: (@Sendable ([UInt8]) -> Void)? {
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

    public var communicator: CommunicatorV2? {
        get { syncMutex.withLock { $0.communicator?.value } }
        set {
            let box = CommunicatorBox(newValue)
            syncMutex.withLock { $0.communicator = box }
            let wired = newValue
            wired?.onGFDIReady = { [weak self, weak wired] in
                guard let self, let communicator = wired else { return }
                // A stale communicator from a previous connection must not
                // mark the current pairing state connected; the identity
                // guard mirrors `gfdiReadyInitCommunicator` in the sync
                // service. The GFDI-ready callback is invoked on the BLE
                // delegate queue, where the state write is confined.
                if self.communicator === communicator {
                    self.markConnectedIfPairing()
                }
                // Forward to the public passthrough used by the file sync
                // and live metrics services, unchanged.
                self.onGFDIReady?()
            }
            wired?.onGFDIRegistrationFailed = { [weak self, weak wired] status in
                guard let self, let communicator = wired else { return }
                // Same identity guard as the GFDI-ready wiring: a stale
                // communicator must not fail the current pairing flow. The
                // callback is invoked on the BLE delegate queue, where the
                // state write is confined.
                if self.communicator === communicator {
                    self.handleGFDIRegistrationFailed(status: status)
                }
            }
        }
    }

    public init(createCentral: Bool = true, shouldAutoConnect: @escaping @Sendable () -> Bool = { true }) {
        self.shouldAutoConnect = shouldAutoConnect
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

    public func startScanning() async {
        await hopToBLEQueue {
            self.startScanningOnQueue(connectedDevices: self.central?.connectedDevices() ?? [])
        }
    }

    public func stopScanning() async {
        await hopToBLEQueue(stopScanningOnQueue)
    }

    public func connect(to device: GarminDevice) async {
        await hopToBLEQueue {
            self.stopScanningOnQueue()
            self.errorStorage.value = nil
            self.pendingConnectIdentifier = device.id
            self.cancelledConnectIdentifiers.remove(device.id)
            // Direct-connect path (background sync, programmatic connect):
            // the Bond step is skipped — no UI — and the flow goes straight
            // to connecting.
            self.seedDirectPairingFlow()
            self.setConnectionState(.connecting)
            self.central?.connect(DiscoveredGarminDevice(identifier: device.id, name: device.name, rssi: device.rssi))
        }
    }

    public func startPairing(to device: GarminDevice) async {
        await hopToBLEQueue {
            self.startPairingOnQueue(to: device)
        }
    }

    public func confirmPairing() async {
        await hopToBLEQueue(confirmPairingOnQueue)
    }

    public func disconnect() async {
        await hopToBLEQueue {
            // User cancel: reset the pairing flow (including a stale askBond
            // with no connection requested), clear the pending device, and
            // disarm the flow's timeout — the flow has exited `initializing`,
            // so a late timeout must not publish an error after an explicit
            // cancel.
            self.pairingStateStorage.value = GarminPairingState()
            self.pendingPairingDevice = nil
            self.pairingTimeoutWorkItem?.cancel()
            self.pairingTimeoutWorkItem = nil
            guard let device = self.connectedDeviceStorage.value else {
                // No connected device yet: while `.connecting` the connect
                // attempt is still in flight, so cancel it at the central —
                // otherwise it completes later and re-enters `.pairing`
                // despite the explicit cancellation.
                if let identifier = self.pendingConnectIdentifier {
                    self.cancelledConnectIdentifiers.insert(identifier)
                    self.central?.disconnect(withIdentifier: identifier)
                    self.pendingConnectIdentifier = nil
                }
                self.connectedDeviceStorage.value = nil
                self.setConnectionState(.disconnected)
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

    public func reconnectToLastDevice() async {
        await hopToBLEQueue {
            guard let id = self.lastKnownDeviceId else { return }
            self.pendingConnectIdentifier = id
            self.cancelledConnectIdentifiers.remove(id)
            // Direct-connect path: bond skipped, straight to connecting.
            self.seedDirectPairingFlow()
            self.setConnectionState(.connecting)
            self.central?.connect(withIdentifier: id)
        }
    }

    public static func bluetoothState(from state: CBManagerState) -> BluetoothState {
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

    /// Internal so tests can drive scanning with a fabricated
    /// connected-device list instead of a real CoreBluetooth central.
    func startScanningOnQueue(connectedDevices: [DiscoveredGarminDevice]) {
        guard bluetoothStateStorage.value == .poweredOn, connectedDeviceStorage.value == nil else { return }
        logger.log("startScanningOnQueue: clearing discovered list (\(discoveredDevicesStorage.value.count) devices)")
        discoveredDevicesStorage.value = []
        // A watch already connected at the OS level does not appear in BLE
        // scan results, so re-merge the connected devices after clearing:
        // the setup list must keep showing them for an explicit user tap.
        mergeConnectedDevicesIntoDiscovered(connectedDevices)
        central?.scan()
        isScanningStorage.value = true
    }

    /// Adds OS-connected devices to the discovered list, deduped by
    /// device identifier. BLE-queue-confined.
    private func mergeConnectedDevicesIntoDiscovered(_ connectedDevices: [DiscoveredGarminDevice]) {
        var devices = discoveredDevicesStorage.value
        for device in connectedDevices {
            guard !devices.contains(where: { $0.id == device.identifier }) else { continue }
            logger.log(
                // swiftlint:disable:next line_length long log string literal
                "mergeConnectedDevices: adding OS-connected device id=\(device.identifier.shortLogHash) name=\(device.name ?? "nil")"
            )
            devices.append(GarminDevice(id: device.identifier, name: device.name, rssi: device.rssi))
        }
        discoveredDevicesStorage.value = devices
    }

    private func stopScanningOnQueue() {
        central?.stopScan()
        isScanningStorage.value = false
    }

    /// Device-list tap: enters the bond-ask phase of the stepped pairing
    /// flow without connecting. The Bond step is always active on this
    /// explicit-selection flow — pairing is mandatory and there is no skip
    /// path. Internal so tests can drive it on the BLE queue. Guard:
    /// Bluetooth on and no active flow. BLE-queue-confined.
    func startPairingOnQueue(to device: GarminDevice) {
        guard bluetoothStateStorage.value == .poweredOn else { return }
        guard pairingStateStorage.value.phase.allowsNewFlow else { return }
        stopScanningOnQueue()
        errorStorage.value = nil
        pendingPairingDevice = device
        pairingStateStorage.value = GarminPairingState()
            .withStep(.bond, status: .active)
            .withStep(.connect, status: .pending)
            .withStep(.initialize, status: .pending)
            .withPhase(.askBond)
    }

    /// The single "Pair" action of the askBond phase: proceeds to connecting
    /// and requests the BLE connection. The Bond step stays active until
    /// GFDI ready proves the secure session. Internal so tests can drive it
    /// on the BLE queue. BLE-queue-confined.
    func confirmPairingOnQueue() {
        guard pairingStateStorage.value.phase == .askBond, let device = pendingPairingDevice else { return }
        pendingConnectIdentifier = device.id
        cancelledConnectIdentifiers.remove(device.id)
        pairingStateStorage.value = pairingStateStorage.value
            .withStep(.connect, status: .active)
            .withPhase(.connecting)
        setConnectionState(.connecting)
        central?.connect(DiscoveredGarminDevice(identifier: device.id, name: device.name, rssi: device.rssi))
    }

    /// Seeds the pairing state for a direct-connect path (reconnect, adopt,
    /// background sync): no bond ask, no UI — bond skipped, connect active,
    /// initialize pending. BLE-queue-confined.
    private func seedDirectPairingFlow() {
        pendingPairingDevice = nil
        pairingStateStorage.value = GarminPairingState()
            .withStep(.bond, status: .skipped)
            .withStep(.connect, status: .active)
            .withStep(.initialize, status: .pending)
            .withPhase(.connecting)
    }

    /// Fails the active pairing steps (Initialize, and Bond while active),
    /// retains the failed phase, publishes the error, and disconnects,
    /// completing the transition to `.disconnected` inline. Callers guard
    /// the phase first. BLE-queue-confined.
    private func failPairingFlow(error: GarminSyncError) {
        pairingStateStorage.value = pairingStateStorage.value
            .failActiveSteps()
            .withPhase(.failed(message: nil))
        errorStorage.value = error
        pendingPairingDevice = nil
        pendingConnectIdentifier = nil
        if let device = connectedDeviceStorage.value {
            central?.disconnect(DiscoveredGarminDevice(identifier: device.id, name: device.name, rssi: device.rssi))
        }
        connectedDeviceStorage.value = nil
        communicator = nil
        setConnectionState(.disconnected)
    }

    /// GFDI registration rejection: the watch refused the GFDI service
    /// registration. Fails the Initialize step (and Bond while active),
    /// publishes `.pairingRegistrationRejected`, and disconnects.
    /// BLE-queue-confined; invoked from the wired
    /// `onGFDIRegistrationFailed` closure on the current communicator.
    private func handleGFDIRegistrationFailed(status: UInt8) {
        guard pairingStateStorage.value.phase == .initializing else { return }
        failPairingFlow(error: .pairingRegistrationRejected)
    }

    /// Initial setup write failure before the GFDI handle was registered
    /// (typically the user declined the iOS system pair prompt): fails the
    /// pairing flow with `.pairingConfirmationFailed` — there is no fallback
    /// to an unpaired connection. Internal so tests can drive it without a
    /// CoreBluetooth peripheral. BLE-queue-confined.
    func pairingErrorReported(connectionIdentifier: UUID) {
        guard pairingStateStorage.value.phase == .initializing else { return }
        guard let device = connectedDeviceStorage.value, device.id == connectionIdentifier else { return }
        failPairingFlow(error: .pairingConfirmationFailed)
    }

    /// Single writer for `connectionStateStorage` transitions. Entering
    /// `.pairing` arms the pairing timeout; every other transition cancels
    /// the pending timeout work item.
    private func setConnectionState(_ state: GarminConnectionState) {
        // Re-entering `.pairing` while already `.pairing` — the post-pairing
        // reconnect's connectionEstablished — returns early WITHOUT
        // cancelling/re-arming the pairing timeout: the original 60s window
        // bounds the whole flow (probe + bond wait + reconnect + handshake).
        if state == .pairing, connectionStateStorage.value == .pairing { return }
        pairingTimeoutWorkItem?.cancel()
        pairingTimeoutWorkItem = nil
        if state == .pairing {
            schedulePairingTimeout()
        }
        connectionStateStorage.value = state
    }

    /// Schedules the pairing-timeout work item on the BLE delegate queue.
    private func schedulePairingTimeout() {
        guard let queue = central?.delegateQueue else { return }
        let item = DispatchWorkItem { [weak self] in
            self?.handlePairingTimeout()
        }
        pairingTimeoutWorkItem = item
        queue.asyncAfter(deadline: .now() + Self.pairingTimeoutInterval, execute: item)
    }

    /// BLE-queue-confined connection establishment: the BLE link is up and
    /// the communicator has been started, but the GFDI handle is not yet
    /// registered — the watch pair request is pending. Reports `.pairing`
    /// and arms the pairing timeout; `.connected` is reported only from the
    /// GFDI-ready hook once the GFDI service handle is registered on the
    /// current communicator. Internal so App tests can drive it on the BLE
    /// queue exactly like the delegate callback does.
    func connectionEstablished(device: GarminDevice, communicator: CommunicatorV2?) {
        // A late `didConnect` for an attempt the user cancelled while
        // `.connecting`, or for a device other than the one currently being
        // connected, must not re-enter `.pairing`: drop the link immediately.
        if
            cancelledConnectIdentifiers.remove(device.id) != nil
            || (pendingConnectIdentifier != nil && pendingConnectIdentifier != device.id)
        {
            central?.disconnect(DiscoveredGarminDevice(identifier: device.id, name: device.name, rssi: device.rssi))
            return
        }
        pendingConnectIdentifier = nil
        pendingPairingDevice = nil
        lastKnownDeviceId = device.id
        hasLastKnownDeviceStorage.value = true
        isScanningStorage.value = false
        connectedDeviceStorage.value = device
        errorStorage.value = nil
        self.communicator = communicator
        // Stepped pairing state: the BLE link is up, so the Connect step
        // completes and the Initialize step becomes active while waiting
        // for GFDI ready (the Bond step is unchanged: active on the
        // explicit flow, skipped on the direct paths). A link that came up
        // without a seeded flow (an OS-level re-attach) is treated as a
        // direct path: bond skipped.
        let pairing = pairingStateStorage.value
        switch pairing.phase {
        case .connecting:
            pairingStateStorage.value = pairing
                .withStep(.connect, status: .done)
                .withStep(.initialize, status: .active)
                .withPhase(.initializing)
        case .idle, .failed:
            pairingStateStorage.value = GarminPairingState()
                .withStep(.bond, status: .skipped)
                .withStep(.connect, status: .done)
                .withStep(.initialize, status: .active)
                .withPhase(.initializing)
        case .askBond, .initializing, .initialized:
            break
        }
        setConnectionState(.pairing)
    }

    /// GFDI-ready transition: the first GFDI register response for the
    /// current communicator while pairing completes the connection. Later
    /// GFDI re-registrations leave the state untouched. The Initialize step
    /// completes, and the Bond step completes if it was active (GFDI ready
    /// is the only observable proof of an established secure session on
    /// iOS). Invoked on the BLE delegate queue from the wired `onGFDIReady`
    /// closure.
    private func markConnectedIfPairing() {
        guard connectionStateStorage.value == .pairing else { return }
        let pairing = pairingStateStorage.value
        if pairing.phase == .initializing {
            var updated = pairing
                .withStep(.initialize, status: .done)
                .withPhase(.initialized)
            if pairing.steps[.bond] == .active {
                updated = updated.withStep(.bond, status: .done)
            }
            pairingStateStorage.value = updated
        }
        setConnectionState(.connected)
    }

    /// Pairing-timeout handler: the GFDI service never became ready within
    /// the pairing timeout while `.pairing` (the Initialize step). Fails the
    /// active steps (Initialize, and Bond while active), retains the failed
    /// phase, publishes the timeout error and disconnects, completing the
    /// transition to `.disconnected` inline (the `didDisconnect` callback
    /// repeats it idempotently when the central confirms the drop). Internal
    /// so tests can invoke it directly on the BLE queue instead of waiting
    /// out the timeout.
    func handlePairingTimeout() {
        guard connectionStateStorage.value == .pairing else { return }
        failPairingFlow(error: .pairingTimedOut)
    }

    /// Power-on handling, BLE-queue-confined. Internal so tests can drive
    /// it with a fabricated connected-device list instead of a real
    /// CoreBluetooth central.
    ///
    /// With auto-connect enabled (a registered, returning user) the first
    /// OS-connected watch is adopted exactly as before. With auto-connect
    /// disabled (a fresh install, no registered device) nothing is
    /// connected: the OS-connected watches are surfaced in the discovered
    /// list so the user can explicitly tap one to start the pairing flow.
    func handleBluetoothPoweredOn(connectedDevices: [DiscoveredGarminDevice]) {
        guard connectedDeviceStorage.value == nil else { return }
        if shouldAutoConnect() {
            adoptConnectedDevice(connectedDevices)
        } else {
            mergeConnectedDevicesIntoDiscovered(connectedDevices)
        }
    }

    private func adoptConnectedDevice(_ connectedDevices: [DiscoveredGarminDevice]) {
        guard let device = connectedDevices.first else { return }
        central?.stopScan()
        isScanningStorage.value = false
        connectedDeviceStorage.value = GarminDevice(id: device.identifier, name: device.name, rssi: device.rssi)
        pendingConnectIdentifier = device.identifier
        cancelledConnectIdentifiers.remove(device.identifier)
        // Direct-connect path: bond skipped, straight to connecting.
        seedDirectPairingFlow()
        setConnectionState(.connecting)
        central?.connect(device)
    }
}

extension BLEGarminRepository: GarminBLECentralDelegate {
    public func garminCentral(_ central: GarminBLECentral, didUpdateState state: CBManagerState) {
        bluetoothStateStorage.value = Self.bluetoothState(from: state)
        if state == .poweredOn {
            handleBluetoothPoweredOn(connectedDevices: central.connectedDevices())
        } else {
            isScanningStorage.value = false
            discoveredDevicesStorage.value = []
            connectedDeviceStorage.value = nil
            pendingConnectIdentifier = nil
            pendingPairingDevice = nil
            cancelledConnectIdentifiers.removeAll()
            // Bluetooth off clears the pairing flow entirely, including a
            // retained failed phase.
            pairingStateStorage.value = GarminPairingState()
            setConnectionState(.disconnected)
            communicator = nil
        }
    }

    public func garminCentral(_ central: GarminBLECentral, didDiscover device: DiscoveredGarminDevice) {
        var devices = discoveredDevicesStorage.value
        guard !devices.contains(where: { $0.id == device.identifier }) else { return }
        devices.append(GarminDevice(id: device.identifier, name: device.name, rssi: device.rssi))
        discoveredDevicesStorage.value = devices
    }

    public func garminCentral(_ central: GarminBLECentral, didConnect connection: GarminPeripheralConnection) {
        connectionEstablished(
            device: GarminDevice(id: connection.identifier, name: connection.name),
            communicator: connection.communicator
        )
    }

    public func garminCentral(
        _ central: GarminBLECentral,
        didDisconnect connection: GarminPeripheralConnection,
        willAttemptReconnect: Bool
    ) {
        handleDidDisconnectOnQueue()
    }

    /// BLE-queue-confined disconnect cleanup: the central confirmed the link
    /// drop. Internal so tests can drive it without a CoreBluetooth
    /// peripheral.
    func handleDidDisconnectOnQueue() {
        connectedDeviceStorage.value = nil
        pendingConnectIdentifier = nil
        pendingPairingDevice = nil
        communicator = nil
        // Reset active pairing phases; a retained failed phase stays
        // observable until the next flow start or an explicit disconnect().
        switch pairingStateStorage.value.phase {
        case .askBond, .connecting, .initializing, .initialized:
            pairingStateStorage.value = GarminPairingState()
        case .idle, .failed:
            break
        }
        setConnectionState(.disconnected)
    }

    public func garminCentral(
        _ central: GarminBLECentral,
        didFailToConnect device: DiscoveredGarminDevice,
        error: (any Error)?
    ) {
        connectedDeviceStorage.value = nil
        pendingPairingDevice = nil
        // A failure arriving when no connect attempt is in flight (state
        // already `.disconnected`) is the expected answer to an explicit
        // cancellation, not a connection error to publish.
        let attemptInFlight = pendingConnectIdentifier != nil || connectionStateStorage.value == .connecting
        pendingConnectIdentifier = nil
        // Stepped pairing state: a failed connect attempt fails the Connect
        // step and retains the failed phase; other active phases reset
        // because the link is gone.
        switch pairingStateStorage.value.phase {
        case .connecting:
            pairingStateStorage.value = pairingStateStorage.value
                .withStep(.connect, status: .failed)
                .withPhase(.failed(message: nil))
        case .askBond, .initializing, .initialized:
            pairingStateStorage.value = GarminPairingState()
        case .idle, .failed:
            break
        }
        setConnectionState(.disconnected)
        if attemptInFlight {
            errorStorage.value = .connectionFailed(deviceName: device.name)
        }
    }

    public func garminCentral(
        _ central: GarminBLECentral,
        didReportPairingError connection: GarminPeripheralConnection,
        error: (any Error)?
    ) {
        pairingErrorReported(connectionIdentifier: connection.identifier)
    }
}
