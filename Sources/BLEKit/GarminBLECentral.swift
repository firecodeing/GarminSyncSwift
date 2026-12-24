#if canImport(CoreBluetooth)
// `@preconcurrency` is required because the CoreBluetooth module carries no
// concurrency annotations. The documented invariant that keeps this safe:
// every CBCentralManager/CBPeripheral delegate callback is delivered on
// ``GarminBLECentral.delegateQueue`` — a dedicated serial queue that is
// never the main thread — so no CoreBluetooth callback touches
// Main-actor-isolated state. See ``GarminBLECentralDelegate``.
@preconcurrency import CoreBluetooth
import GarminCore

/// Bluetooth central for the Garmin GFDI service.
///
/// The ``CBCentralManager`` is created with ``delegateQueue``, a dedicated
/// serial queue that serves all central and peripheral delegate callbacks
/// (a CoreBluetooth platform requirement) instead of the main queue. All
/// mutable state is single-writer confined to ``delegateQueue``: callers
/// must invoke the public methods on that queue — the device repository
/// hops its commands onto it. The same queue confines the packet pipeline,
/// because each connection's ``CommunicatorV2`` delivers its callbacks from
/// the peripheral delegate on ``delegateQueue``.
public final class GarminBLECentral: NSObject {
    /// Dedicated serial delegate queue — the confinement domain for the
    /// central, its peripheral connections, and the GFDI packet pipeline.
    public let delegateQueue: DispatchQueue
    /// Marks ``delegateQueue`` so queue confinement can be verified:
    /// delegate callbacks observe this key (asserted by BLEKitTests).
    static let delegateQueueKey = DispatchSpecificKey<Int>()

    public weak var delegate: GarminBLECentralDelegate?
    private let central: CBCentralManager
    private let onGFDIPacket: ([UInt8]) -> Void
    private let logger = SyncLogger(category: "ble")
    private var connections: [UUID: GarminPeripheralConnection] = [:]
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var connecting: Set<UUID> = []
    private var desiredConnections: Set<UUID> = []
    private var pendingIdentifierConnects: Set<UUID> = []
    private var restoredPeripherals: [CBPeripheral] = []
    /// Identifiers with an expected intentional reconnect drop in flight: the
    /// drop is suppressed and the peripheral re-attached instead of forwarded
    /// (see the ordered cases in ``didDisconnectPeripheral``).
    private var bondReconnectPending: Set<UUID> = []
    /// One reconnect gate per device identifier for the lifetime of the
    /// pairing flow: at most one reconnect per device.
    private var bondReconnectGates: [UUID: BondReconnectGate] = [:]

    public init(
        restoreIdentifier: String? = nil,
        delegate: GarminBLECentralDelegate? = nil,
        onGFDIPacket: @escaping ([UInt8]) -> Void
    ) {
        self.delegate = delegate
        self.onGFDIPacket = onGFDIPacket
        delegateQueue = DispatchQueue(label: "com.garminsync.ble.central")
        delegateQueue.setSpecific(key: Self.delegateQueueKey, value: 1)
        var options: [String: Any] = [:]
        if let restoreIdentifier {
            options[CBCentralManagerOptionRestoreIdentifierKey] = restoreIdentifier
        }
        central = CBCentralManager(delegate: nil, queue: delegateQueue, options: options)
        super.init()
        central.delegate = self
    }

    /// Current central state. ``CBCentralManager`` is thread-safe, so this
    /// read is safe from any thread.
    public var state: CBManagerState {
        central.state
    }

    /// Starts scanning. Must be called on ``delegateQueue``.
    ///
    /// Scans without a service UUID filter: Garmin watches do not include the
    /// GFDI service in their advertisement packets, so a filtered scan would
    /// never discover them. Only Garmin advertisements are forwarded to the
    /// delegate (see ``GarminAdvertisementFilter``).
    public func scan() {
        guard central.state == .poweredOn else { return }
        for identifier in connecting {
            if let peripheral = peripherals[identifier] {
                central.cancelPeripheralConnection(peripheral)
            }
        }
        connecting.removeAll()
        central.stopScan()
        logger.log("Starting unfiltered BLE scan (no service UUID filter)")
        central.scanForPeripherals(withServices: nil)
    }

    /// Stops scanning. Must be called on ``delegateQueue``.
    public func stopScan() {
        guard central.state == .poweredOn else { return }
        logger.log("Stopping BLE scan")
        central.stopScan()
    }

    public func connectedDevices() -> [DiscoveredGarminDevice] {
        guard central.state == .poweredOn else { return [] }
        return central.retrieveConnectedPeripherals(withServices: [CBUUIDBridge.cbUUID(GarminML.service)]).map {
            DiscoveredGarminDevice(peripheral: $0, rssi: 0)
        }
    }

    /// Must be called on ``delegateQueue``.
    public func connect(_ device: DiscoveredGarminDevice) {
        connect(withIdentifier: device.identifier)
    }

    /// Must be called on ``delegateQueue``.
    public func connect(withIdentifier identifier: UUID) {
        guard central.state == .poweredOn else { return }
        desiredConnections.insert(identifier)
        let service = CBUUIDBridge.cbUUID(GarminML.service)
        let connected = central.retrieveConnectedPeripherals(withServices: [service])
        let peripheral = connected.first { $0.identifier == identifier }
            ?? central.retrievePeripherals(withIdentifiers: [identifier]).first
        if let peripheral {
            logger.log(
                "connect request identifier=\(identifier.shortLogHash) peripheral=retrieved state=\(peripheral.state)"
            )
            attach(peripheral)
        } else {
            logger.log(
                "connect request identifier=\(identifier.shortLogHash) peripheral=not-retrieved fallback=scan"
            )
            pendingIdentifierConnects.insert(identifier)
            scan()
        }
    }

    /// Must be called on ``delegateQueue``.
    public func disconnect(_ device: DiscoveredGarminDevice) {
        disconnect(withIdentifier: device.identifier)
    }

    /// Must be called on ``delegateQueue``.
    public func disconnect(withIdentifier identifier: UUID) {
        desiredConnections.remove(identifier)
        pendingIdentifierConnects.remove(identifier)
        // The user cancel ends the pairing flow: clear any in-flight
        // reconnect drop and the device's reconnect gate so a later pairing
        // flow gets a fresh one. The cancel always wins over a pending
        // intentional drop (case 1 in ``didDisconnectPeripheral``).
        bondReconnectPending.remove(identifier)
        bondReconnectGates.removeValue(forKey: identifier)
        // The peripheral may still be in its `connecting` set — the BLE link
        // is not up yet and no `GarminPeripheralConnection` exists — so fall
        // back to the attached peripheral and cancel the in-flight
        // connection attempt too, or it completes later and re-establishes
        // the link the caller just cancelled.
        guard let peripheral = connections[identifier]?.peripheral ?? peripherals[identifier] else { return }
        connecting.remove(identifier)
        central.cancelPeripheralConnection(peripheral)
    }

    private func attach(_ peripheral: CBPeripheral) {
        let identifier = peripheral.identifier
        guard connections[identifier] == nil, !connecting.contains(identifier) else {
            logger.log("attach identifier=\(identifier.shortLogHash) skipped (connection exists or already connecting)")
            return
        }
        peripherals[identifier] = peripheral
        if peripheral.state == .connected {
            // Already connected at the OS level: didConnect will not fire
            // again, so set up the connection directly.
            logger.log("attach identifier=\(identifier.shortLogHash) already-connected; starting connection directly")
            startConnection(for: peripheral)
            return
        }
        connecting.insert(identifier)
        logger.log("attach identifier=\(identifier.shortLogHash) calling central.connect")
        central.connect(peripheral)
    }

    private func startConnection(for peripheral: CBPeripheral) {
        central.stopScan()
        let connection = GarminPeripheralConnection(
            peripheral: peripheral,
            delegateQueue: delegateQueue,
            onGFDIPacket: onGFDIPacket,
            onReady: { [weak self] ready in
                guard let self else { return }
                self.connections[ready.identifier] = ready
                self.delegate?.garminCentral(self, didConnect: ready)
            },
            onPairingError: { [weak self] connection, error in
                guard let self, let registered = self.connections[connection.identifier] else { return }
                self.delegate?.garminCentral(self, didReportPairingError: registered, error: error)
            },
            onBondReconnectRequested: { [weak self] connection in
                guard let self else { return false }
                return self.requestBondReconnect(connection)
            }
        )
        connections[peripheral.identifier] = connection
        connection.start()
    }

    /// Consumes the one-per-device reconnect gate for `identifier`, creating
    /// the gate on first use. Must run on ``delegateQueue``.
    private func consumeReconnectGate(for identifier: UUID) -> Bool {
        var gate = bondReconnectGates[identifier] ?? BondReconnectGate()
        let allowed = gate.consume()
        bondReconnectGates[identifier] = gate
        return allowed
    }

    /// Handles the connection's `.reconnect` probe action: consumes the
    /// one-per-device gate and, when granted, drops the link so the stored
    /// bond re-encrypts it on a fresh connection — the drop is then
    /// suppressed and the peripheral re-attached in
    /// ``centralManager(_:didDisconnectPeripheral:error:)`` (case 2), which
    /// also removes the connection. The connection deliberately STAYS
    /// registered in `connections` until the drop is confirmed: if the user
    /// cancels in between, case (1) still finds the connection and forwards
    /// the cancel instead of silently swallowing it. When the gate is
    /// already consumed the request is denied and the connection keeps
    /// waiting in place until the 60s deadline. Must run on
    /// ``delegateQueue``.
    func requestBondReconnect(_ connection: GarminPeripheralConnection) -> Bool {
        let identifier = connection.identifier
        guard consumeReconnectGate(for: identifier) else {
            logger.log("bondReconnect denied identifier=\(identifier.shortLogHash) gate=exhausted")
            return false
        }
        logger.log("bondReconnect granted identifier=\(identifier.shortLogHash)")
        bondReconnectPending.insert(identifier)
        central.cancelPeripheralConnection(connection.peripheral)
        return true
    }
}

extension GarminBLECentral: CBCentralManagerDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        logger.log("Central state changed to \(central.state)")
        if central.state == .poweredOn {
            let restored = restoredPeripherals
            restoredPeripherals = []
            for peripheral in restored {
                desiredConnections.insert(peripheral.identifier)
                attach(peripheral)
            }
            reattachDesiredConnections()
        } else {
            connecting.removeAll()
            // Bluetooth off ends every pairing flow: a stale reconnect drop
            // marker must not suppress a later, unrelated drop.
            bondReconnectPending.removeAll()
            bondReconnectGates.removeAll()
        }
        delegate?.garminCentral(self, didUpdateState: central.state)
    }

    private func reattachDesiredConnections() {
        for identifier in desiredConnections {
            if let existing = connections[identifier], existing.peripheral.state == .connected {
                continue
            }
            connections.removeValue(forKey: identifier)
            if let peripheral = central.retrievePeripherals(withIdentifiers: [identifier]).first {
                attach(peripheral)
            }
        }
    }

    public func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        let peripherals = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
        for peripheral in peripherals {
            restoredPeripherals.append(peripheral)
        }
    }

    public func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name
        let manufacturerData = (advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data).map { [UInt8]($0) }
        let isGarmin = GarminAdvertisementFilter.isGarminAdvertisement(
            manufacturerData: manufacturerData,
            localName: name
        )
        let companyID = GarminAdvertisementFilter.companyIdentifier(manufacturerData: manufacturerData)
            .map { String(format: "0x%04X", $0) } ?? "none"
        let manufacturerHex = manufacturerData.map { HexEncoding.encodeSpaced($0) } ?? "none"
        let serviceUUIDs = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID])?
            .map(\.uuidString) ?? []
        logger.log(
            "didDiscover name=\(name ?? "nil") companyID=\(companyID) manufacturer=\(manufacturerHex) " +
                "garmin=\(isGarmin) rssi=\(RSSI.intValue) services=\(serviceUUIDs)"
        )
        if isGarmin {
            delegate?.garminCentral(
                self,
                didDiscover: DiscoveredGarminDevice(identifier: peripheral.identifier, name: name, rssi: RSSI.intValue)
            )
        }
        // Connect-by-identifier runs for every discovered peripheral, Garmin or
        // not: a pending identifier may belong to a device the filter did not
        // match, and tapping a listed device must still connect.
        if pendingIdentifierConnects.remove(peripheral.identifier) != nil {
            attach(peripheral)
        }
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connecting.remove(peripheral.identifier)
        logger.log("didConnect identifier=\(peripheral.identifier.shortLogHash)")
        startConnection(for: peripheral)
    }

    public func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        connecting.remove(peripheral.identifier)
        peripherals.removeValue(forKey: peripheral.identifier)
        desiredConnections.remove(peripheral.identifier)
        bondReconnectPending.remove(peripheral.identifier)
        bondReconnectGates.removeValue(forKey: peripheral.identifier)
        logger.log(
            "didFailToConnect identifier=\(peripheral.identifier.shortLogHash) " +
                "error=\(error?.localizedDescription ?? "none")"
        )
        let device = DiscoveredGarminDevice(peripheral: peripheral, rssi: 0)
        delegate?.garminCentral(self, didFailToConnect: device, error: error)
    }

    public func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        let identifier = peripheral.identifier
        logger.log("didDisconnect identifier=\(identifier.shortLogHash) error=\(error?.localizedDescription ?? "none")")
        peripherals.removeValue(forKey: identifier)

        // ORDERED CASES — safety-critical invariant: every future drop path
        // must go through these cases in this order, or the repository could
        // be stranded in `.pairing`. (1) The user cancel ALWAYS wins: an
        // identifier no longer in `desiredConnections` is an explicit cancel
        // and is forwarded exactly as today.
        guard desiredConnections.contains(identifier) else {
            bondReconnectPending.remove(identifier)
            bondReconnectGates.removeValue(forKey: identifier)
            guard let connection = connections.removeValue(forKey: identifier) else { return }
            delegate?.garminCentral(self, didDisconnect: connection, willAttemptReconnect: false)
            return
        }
        // (2) Expected intentional drop: our own reconnect request. Suppress
        // the forward, drop the old connection/peripheral entries and
        // re-attach the same peripheral — the fresh connection re-probes on
        // the now-encrypted link.
        if bondReconnectPending.remove(identifier) != nil {
            logger.log("bondReconnect dropSuppressed reconnecting identifier=\(identifier.shortLogHash)")
            connections.removeValue(forKey: identifier)
            attach(peripheral)
            return
        }
        guard let connection = connections[identifier] else { return }
        // (3)/(4) The watch dropped the link during the bond wait.
        if connection.isAwaitingBond {
            if consumeReconnectGate(for: identifier) {
                // (3) Gate available: suppress the forward and re-attach so
                // the fresh connection re-probes on a reconnected link.
                logger.log("bondReconnect dropSuppressed reconnecting identifier=\(identifier.shortLogHash)")
                connections.removeValue(forKey: identifier)
                attach(peripheral)
                return
            }
            // (4) Gate exhausted: do NOT forward the drop (the repository
            // state is preserved). Fail the bond wait BEFORE removing the
            // connection from `connections` so the pairing error still
            // reaches the repository (failPairingFlow -> .pairingConfirmationFailed),
            // then clean up the central state.
            connection.failBondWait(reason: "link dropped during bond wait with the reconnect gate exhausted")
            connections.removeValue(forKey: identifier)
            bondReconnectGates.removeValue(forKey: identifier)
            return
        }
        // (5) Normal forward, exactly as today. The flow is over: clear the
        // device's reconnect gate so a later pairing flow gets a fresh one.
        desiredConnections.remove(identifier)
        bondReconnectGates.removeValue(forKey: identifier)
        connections.removeValue(forKey: identifier)
        delegate?.garminCentral(self, didDisconnect: connection, willAttemptReconnect: false)
    }
}
#endif
