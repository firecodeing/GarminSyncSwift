#if canImport(CoreBluetooth)
// `@preconcurrency` keeps the CoreBluetooth delegate conformance usable
// without concurrency annotations; the documented invariant (see
// ``GarminBLECentral``) is that every callback below is delivered on the
// central's dedicated serial delegate queue, never the main thread.
@preconcurrency import CoreBluetooth
import GarminCore

/// A connected Garmin peripheral.
///
/// Not Main-actor-isolated: CoreBluetooth delivers the ``CBPeripheralDelegate``
/// callbacks below on the central's dedicated serial delegate queue, which is
/// the single-writer confinement domain for this type's mutable state
/// (``transport``, ``communicator``) and for the ``CommunicatorV2`` packet
/// pipeline they drive.
public final class GarminPeripheralConnection: NSObject {
    public let peripheral: CBPeripheral
    public private(set) var communicator: CommunicatorV2?
    private let onGFDIPacket: ([UInt8]) -> Void
    private let onReady: (GarminPeripheralConnection) -> Void
    /// Invoked when the initial setup write or the handshake notify-enable
    /// fails before the GFDI handle was registered (the user declined the
    /// iOS system pair prompt, or the link could not be encrypted). Set at
    /// init by ``GarminBLECentral``; invoked on the delegate queue before the
    /// write failure is handed to the transport.
    private let onPairingError: (GarminPeripheralConnection, (any Error)?) -> Void
    /// Invoked when the bond probe asks for a reconnect (the in-place bond
    /// wait ran past its bound while the pairing dialog was still open).
    /// Injected by ``GarminBLECentral`` at start; returns whether the
    /// reconnect was granted — when denied (the one-per-device gate is
    /// already consumed) the connection keeps waiting in place.
    private let onBondReconnectRequested: (GarminPeripheralConnection) -> Bool
    private var transport: GarminPeripheralTransport?
    private let logger = SyncLogger(category: "ble")
    /// Serial delegate queue injected by ``GarminBLECentral``. Every bond-wait
    /// retry timer is scheduled on it via `asyncAfter`, so the probe state
    /// below keeps the single-writer confinement documented on
    /// ``GarminBLECentral``.
    private let delegateQueue: DispatchQueue
    /// The receive characteristic UUID selected at discovery; notify-state
    /// callbacks feed pairing failure reporting only for this characteristic.
    private var receiveCharacteristicUUID: UUID?
    /// The bond-trigger probe state machine, active from characteristic
    /// discovery until the probe resolves (bond established, no protected
    /// characteristic found, or failure).
    private var bondProbe: BondProbeState?
    /// The characteristic the current probe read targets.
    private weak var probeTarget: CBCharacteristic?
    /// Invalidates stale bond-wait retry timers: bumped whenever a probe
    /// read is issued or the probe settles.
    private var probeRetryGeneration = 0
    /// The characteristic pair selected at discovery, held so the
    /// handshake can start after the bond probe resolves.
    private var discoveredForHandshake: DiscoveredMLCharacteristics?

    /// The pairing-trigger characteristic, probed first: a read on it is
    /// what makes iOS initiate pairing with the watch (writes and
    /// subscribes never do).
    private static let pairingTriggerUUID = UUID(
        uuidString: "6A4E2803-667B-11E3-949A-0800200C9A66"
    ) ?? UUID()

    init(
        peripheral: CBPeripheral,
        delegateQueue: DispatchQueue,
        onGFDIPacket: @escaping ([UInt8]) -> Void,
        onReady: @escaping (GarminPeripheralConnection) -> Void,
        onPairingError: @escaping (GarminPeripheralConnection, (any Error)?) -> Void,
        onBondReconnectRequested: @escaping (GarminPeripheralConnection) -> Bool
    ) {
        self.peripheral = peripheral
        self.delegateQueue = delegateQueue
        self.onGFDIPacket = onGFDIPacket
        self.onReady = onReady
        self.onPairingError = onPairingError
        self.onBondReconnectRequested = onBondReconnectRequested
        super.init()
        peripheral.delegate = self
    }

    public var identifier: UUID {
        peripheral.identifier
    }

    public var name: String? {
        peripheral.name
    }

    public func start() {
        logger.log("start identifier=\(identifier.shortLogHash) discovering GFDI services")
        // Discover only the GFDI service: the bond probe and the handshake
        // operate exclusively on its characteristics.
        peripheral.discoverServices([CBUUIDBridge.cbUUID(GarminML.service)])
    }

    /// Whether the bond probe is waiting on a frozen bond target: the pairing
    /// dialog may still be open and the link can drop (by the watch or by an
    /// intentional reconnect) at any moment. The central consults this in its
    /// ordered `didDisconnectPeripheral` cases.
    var isAwaitingBond: Bool {
        bondProbe?.bondTarget != nil
    }

    /// Fails the bond wait: logs and reports through ``onPairingError`` so the
    /// repository fails the pairing flow. Used when the link drops during the
    /// bond wait and the reconnect gate is already exhausted — the drop itself
    /// is not forwarded (the repository state is preserved), so the flow fails
    /// here instead of stranding the repository in `.pairing`. Must run on
    /// ``delegateQueue``.
    func failBondWait(reason: String) {
        logger.log("bondProbe outcome=failed reason=\(reason) event=failBondWait")
        clearProbeState()
        onPairingError(self, nil)
    }

    private func describe(_ error: Error?) -> String {
        error?.localizedDescription ?? "none"
    }

    /// Bounded hex preview of incoming data, in the transport logs' style.
    private static func hexPreview(_ data: [UInt8], limit: Int = 12) -> String {
        let hex = HexEncoding.encode(data.prefix(limit))
        let suffix = data.count > limit ? "… (\(data.count)B)" : ""
        return hex + suffix
    }

    /// Whether the error is a CoreBluetooth ATT insufficient-authentication or
    /// insufficient-encryption failure — the signal that iOS is (or should be)
    /// pairing the watch.
    private func isInsufficientSecurity(_ error: Error?) -> Bool {
        guard let error else { return false }
        if let attError = error as? CBATTError {
            return attError.code == .insufficientAuthentication || attError.code == .insufficientEncryption
        }
        let nsError = error as NSError
        guard nsError.domain == CBATTErrorDomain else { return false }
        return nsError.code == CBATTError.Code.insufficientAuthentication.rawValue
            || nsError.code == CBATTError.Code.insufficientEncryption.rawValue
    }

    /// Builds the bond probe list and issues the first protected read.
    ///
    /// The probe list is the pairing-trigger characteristic plus the ML
    /// receive family, intersected with the discovered GFDI characteristics
    /// that support reads — 6A4E2803 first, then the family in order, one
    /// read at a time. iOS only initiates pairing from READ operations that
    /// fail with insufficient authentication, so the first such failure
    /// freezes as the bond target and the probe waits out the pairing
    /// dialog. Must run on ``delegateQueue``.
    private func startBondProbe(characteristics: [CBCharacteristic]) {
        let readable = Set(
            characteristics.filter { $0.properties.contains(.read) }
                .map { CBUUIDBridge.uuid($0.uuid) }
        )
        let probeUUIDs = ([Self.pairingTriggerUUID] + GarminML.receiveCharacteristics)
            .filter { readable.contains($0) }
        guard
            let firstUUID = probeUUIDs.first,
            let first = characteristics.first(where: { CBUUIDBridge.uuid($0.uuid) == firstUUID }) else
        {
            // No readable probe characteristic: no read can trigger the
            // bond, so the handshake starts directly. A watch that protects
            // its writes only fails the first handshake write immediately
            // through ``onPairingError``.
            logger.log(
                "bondProbe start identifier=\(identifier.shortLogHash) characteristics=\(probeUUIDs.count) " +
                    "outcome=noProtectedCharacteristic"
            )
            startHandshake()
            return
        }
        bondProbe = BondProbeState(characteristics: probeUUIDs)
        logger.log(
            "bondProbe start identifier=\(identifier.shortLogHash) " +
                "characteristics=\(probeUUIDs.count) first=\(firstUUID)"
        )
        issueProbeRead(first)
    }

    /// Issues a probe read on `characteristic`, superseding any pending
    /// bond-wait retry timer. Must run on ``delegateQueue``.
    private func issueProbeRead(_ characteristic: CBCharacteristic) {
        probeRetryGeneration += 1
        probeTarget = characteristic
        peripheral.readValue(for: characteristic)
    }

    /// Schedules the bond-wait re-read on ``delegateQueue`` after `delay`,
    /// guarded against stale timers by ``probeRetryGeneration``. Must run on
    /// ``delegateQueue``.
    private func scheduleProbeRetry(for uuid: UUID, delay: TimeInterval) {
        probeRetryGeneration += 1
        let generation = probeRetryGeneration
        delegateQueue.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            // A stale timer (superseded by a newer probe action or a
            // settled probe) must not issue another read.
            guard generation == self.probeRetryGeneration, self.bondProbe != nil else { return }
            guard let target = self.probeTarget, CBUUIDBridge.uuid(target.uuid) == uuid else { return }
            self.issueProbeRead(target)
        }
    }

    /// Clears the probe state and invalidates any pending bond-wait retry
    /// timer.
    private func clearProbeState() {
        bondProbe = nil
        probeTarget = nil
        probeRetryGeneration += 1
    }

    /// Starts the communicator handshake after the bond probe resolved
    /// (bond established or no protected characteristic found). onReady was
    /// already invoked before the probe and is not called again.
    /// Must run on ``delegateQueue``.
    private func startHandshake() {
        guard let communicator, let discovered = discoveredForHandshake else { return }
        logger.log("handshake start identifier=\(identifier.shortLogHash)")
        communicator.start(discovered: discovered)
    }

    /// The GFDI characteristic with `uuid`, looked up from the peripheral's
    /// discovered services.
    private func gfdiCharacteristic(with uuid: UUID) -> CBCharacteristic? {
        let serviceCBUUID = CBUUIDBridge.cbUUID(GarminML.service)
        return peripheral.services?
            .first { $0.uuid == serviceCBUUID }?
            .characteristics?
            .first { CBUUIDBridge.uuid($0.uuid) == uuid }
    }

    /// Routes one probe-characteristic value callback through the bond
    /// probe state machine. Probe values are logged and never forwarded to
    /// the communicator pipeline. Must run on ``delegateQueue``.
    private func handleProbeUpdate(for characteristic: CBCharacteristic, error: Error?) {
        let characteristicUUID = CBUUIDBridge.uuid(characteristic.uuid)
        guard var probe = bondProbe else { return }
        guard let target = probeTarget, target.uuid == characteristic.uuid else {
            // A late or duplicate callback for a probe characteristic that
            // is not the current target: log and drop.
            logger.log("bondProbe stale characteristic=\(characteristicUUID) ignored")
            return
        }
        let event: BondProbeEvent
        if error == nil, let value = characteristic.value {
            logger.log(
                "bondProbe read characteristic=\(characteristicUUID) value=\(Self.hexPreview([UInt8](value)))"
            )
            event = .readSucceeded(characteristic: characteristicUUID)
        } else if isInsufficientSecurity(error) {
            logger.log(
                "bondProbe read characteristic=\(characteristicUUID) " +
                    "error=\(describe(error)) insufficientSecurity=true"
            )
            event = .readFailedInsufficientSecurity(characteristic: characteristicUUID)
        } else {
            let detail = describe(error)
            logger.log(
                "bondProbe read characteristic=\(characteristicUUID) " +
                    "error=\(detail) insufficientSecurity=false"
            )
            event = .readFailedOther(characteristic: characteristicUUID, detail: detail)
        }
        let wasAwaitingBond = probe.bondTarget != nil
        let action = probe.record(event: event)
        bondProbe = probe
        if !wasAwaitingBond, case .awaitBond(let uuid, _) = action {
            // The first insufficient-security read is the pairing trigger.
            logger.log("bondProbe trigger characteristic=\(uuid)")
        }
        applyProbeAction(action, error: error)
    }

    /// Acts on a ``BondProbeAction`` from the probe state machine. Must run
    /// on ``delegateQueue``.
    private func applyProbeAction(_ action: BondProbeAction, error: (any Error)?) {
        switch action {
        case .readNext(let uuid):
            guard let next = gfdiCharacteristic(with: uuid) else {
                // Impossible: the probe list was built from these
                // characteristics. Fall back to the handshake rather than
                // stalling until the pairing timeout.
                logger.log("bondProbe readNext characteristic=\(uuid) missing outcome=noProtectedCharacteristic")
                clearProbeState()
                startHandshake()
                return
            }
            issueProbeRead(next)
        case .awaitBond(let uuid, let delay):
            logger.log(
                "bondProbe retryScheduled characteristic=\(uuid) " +
                    "delay=\(delay)s attempt=\(bondProbe?.bondAttempts ?? 0)"
            )
            scheduleProbeRetry(for: uuid, delay: delay)
        case .reconnect(let delay):
            logger.log(
                "bondReconnect requested identifier=\(identifier.shortLogHash) " +
                    "delay=\(delay)s attempt=\(bondProbe?.bondAttempts ?? 0)"
            )
            if onBondReconnectRequested(self) {
                // Granted: the central cancels the link, suppresses the drop
                // and re-attaches the peripheral, so the stored bond
                // re-encrypts the fresh connection. Stop probe traffic on the
                // dying connection.
                logger.log("bondReconnect dropSuppressed reconnecting identifier=\(identifier.shortLogHash)")
                clearProbeState()
            } else {
                // Denied (the one-per-device gate is already consumed): keep
                // waiting in place with the carried delay — the bond wait runs
                // to the 60s deadline, so dialog time is never cut short on
                // the second connection.
                logger.log("bondReconnect denied identifier=\(identifier.shortLogHash) event=keepWaitingInPlace")
                if let uuid = bondProbe?.bondTarget {
                    scheduleProbeRetry(for: uuid, delay: delay)
                }
            }
        case .bondEstablished(let uuid):
            logger.log("bondProbe outcome=bondEstablished characteristic=\(uuid)")
            clearProbeState()
            startHandshake()
        case .fallbackNoProtectedCharacteristic:
            logger.log("bondProbe outcome=noProtectedCharacteristic")
            clearProbeState()
            startHandshake()
        case .failed(let reason):
            logger.log("bondProbe outcome=failed reason=\(reason)")
            clearProbeState()
            onPairingError(self, error)
        case .ignored:
            break
        }
    }
}

extension GarminPeripheralConnection: CBPeripheralDelegate {
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let serviceCBUUID = CBUUIDBridge.cbUUID(GarminML.service)
        guard let service = peripheral.services?.first(where: { $0.uuid == serviceCBUUID }) else {
            logger.log(
                "didDiscoverServices identifier=\(peripheral.identifier.shortLogHash) gfdiService=missing " +
                    "error=\(describe(error))"
            )
            return
        }
        logger.log(
            "didDiscoverServices identifier=\(peripheral.identifier.shortLogHash) gfdiService=found " +
                "error=\(describe(error))"
        )
        peripheral.discoverCharacteristics(nil, for: service)
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        let characteristics = service.characteristics ?? []
        var notifiable: Set<UUID> = []
        var writable: Set<UUID> = []
        for characteristic in characteristics {
            let uuid = CBUUIDBridge.uuid(characteristic.uuid)
            if characteristic.properties.contains(.notify) || characteristic.properties.contains(.indicate) {
                notifiable.insert(uuid)
            }
            if characteristic.properties.contains(.write) || characteristic.properties.contains(.writeWithoutResponse) {
                writable.insert(uuid)
            }
        }
        let discovered = DiscoveredMLCharacteristics(notifiable: notifiable, writable: writable)
        guard let pair = discovered.selectPair() else {
            logger.log(
                "didDiscoverCharacteristics identifier=\(peripheral.identifier.shortLogHash) " +
                    "count=\(characteristics.count) pair=none error=\(describe(error))"
            )
            return
        }
        logger.log(
            "didDiscoverCharacteristics identifier=\(peripheral.identifier.shortLogHash) " +
                "count=\(characteristics.count) pair=selected receive=\(pair.receive) transmit=\(pair.transmit)"
        )
        let receive = characteristics.first { $0.uuid == CBUUIDBridge.cbUUID(pair.receive) }
        let transmit = characteristics.first { $0.uuid == CBUUIDBridge.cbUUID(pair.transmit) }
        guard let receive, let transmit else {
            logger.log(
                "didDiscoverCharacteristics identifier=\(peripheral.identifier.shortLogHash) " +
                    "pair=selected but receive/transmit characteristic missing"
            )
            return
        }
        receiveCharacteristicUUID = pair.receive
        // Gadgetbridge writes the data channel with GATT response (the default
        // write type). Without-response flow control starves against the
        // watch's small buffer: canSendWriteWithoutResponse clears roughly one
        // packet per incoming notification, so acks queue behind stale acks
        // and the peer livelocks on retransmissions.
        var writeType: CBCharacteristicWriteType = .withResponse
        if !transmit.properties.contains(.write), transmit.properties.contains(.writeWithoutResponse) {
            writeType = .withoutResponse
        }
        let transport = GarminPeripheralTransport(
            peripheral: peripheral,
            receive: receive,
            transmit: transmit,
            writeType: writeType
        )
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: onGFDIPacket)
        communicator.updateMaxWriteSize(max(20, peripheral.maximumWriteValueLength(for: writeType)))
        self.transport = transport
        self.communicator = communicator
        discoveredForHandshake = discovered
        // onReady runs BEFORE the bond probe: the repository enters
        // .initializing and arms its 60s pairing timeout for the whole
        // probe + bond-wait + handshake window. It is invoked exactly once;
        // communicator.start happens later in startHandshake().
        logger.log("onReady identifier=\(identifier.shortLogHash)")
        onReady(self)
        startBondProbe(characteristics: characteristics)
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        let characteristicUUID = CBUUIDBridge.uuid(characteristic.uuid)
        if let probe = bondProbe, probe.contains(characteristicUUID) {
            // Probe traffic never reaches the communicator pipeline: while
            // the probe is active the communicator has not started, and any
            // probe-characteristic callback is consumed here.
            handleProbeUpdate(for: characteristic, error: error)
            return
        }
        guard error == nil, let value = characteristic.value else { return }
        // Log every incoming frame before routing: data arriving while no
        // communicator is attached (silently dropped by the optional chaining
        // below) stays visible in the on-device probe logs.
        logger.debug(
            "didUpdateValueFor identifier=\(peripheral.identifier.shortLogHash) " +
                "characteristic=\(characteristicUUID) bytes=\(value.count) " +
                "hex=\(Self.hexPreview([UInt8](value))) communicator=\(communicator == nil ? "nil" : "active")"
        )
        communicator?.didReceive(from: characteristicUUID, [UInt8](value))
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        // setNotifyValue(true) results were previously unlogged: if the watch
        // rejects notifications on a characteristic the silent failure looks
        // identical to the watch never sending data.
        let characteristicUUID = CBUUIDBridge.uuid(characteristic.uuid)
        logger.log(
            "didUpdateNotificationStateFor identifier=\(peripheral.identifier.shortLogHash) " +
                "characteristic=\(characteristicUUID) " +
                "isNotifying=\(characteristic.isNotifying) error=\(describe(error))"
        )
        guard characteristicUUID == receiveCharacteristicUUID else { return }
        if isInsufficientSecurity(error) {
            // The handshake notify-enable cannot complete on a plaintext
            // link: report the failure immediately so the pairing flow
            // surfaces it instead of waiting out the timeout.
            logger.log(
                "pairing-retry identifier=\(identifier.shortLogHash) " +
                    "operation=notifications event=failed error=\(describe(error))"
            )
            onPairingError(self, error)
        }
        // Success and other errors keep the log-only behavior.
    }

    public func peripheral(_ peripheral: CBPeripheral, peripheralIsReady toSendWriteWithoutResponse: Bool) {
        transport?.handleReadyToWrite()
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard let transport, characteristic.uuid == transport.transmitCBUUID else { return }
        // The ATT write result was previously unlogged, leaving a blind spot
        // on the initial setup write: an ack proves the watch received the
        // frame even when it never answers with a handle-management response.
        logger.log(
            "didWriteValueFor identifier=\(peripheral.identifier.shortLogHash) " +
                "transmit=\(CBUUIDBridge.uuid(characteristic.uuid)) " +
                "result=\(error == nil ? "ack" : describe(error)) " +
                "gfdiRegistered=\(communicator?.hasGFDIHandle == true)"
        )
        if error == nil {
            transport.handleWriteCompleted()
        } else {
            // The initial setup write (the communicator's close-all-services
            // write) fails when the system pair request was declined or
            // encryption cannot be established; no GFDI handle exists yet at
            // that point. Report it so the pairing flow surfaces the failure
            // instead of waiting out the timeout — an insufficient-security
            // failure takes this same immediate path, with no retry. Writes
            // after GFDI ready are unaffected.
            if communicator?.hasGFDIHandle == false {
                logger.log(
                    "pairing-retry identifier=\(identifier.shortLogHash) " +
                        "operation=closeAllServicesWrite event=failed error=\(describe(error))"
                )
                onPairingError(self, error)
            }
            transport.handleWriteFailed()
        }
    }
}
#endif
