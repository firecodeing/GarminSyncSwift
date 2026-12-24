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
    /// Invoked when the initial setup write fails before the GFDI handle was
    /// registered (the user declined the iOS system pair prompt, or the
    /// pairing retry budget/deadline was exhausted). Set at init by
    /// ``GarminBLECentral``; invoked on the delegate queue before the write
    /// failure is handed to the transport.
    private let onPairingError: (GarminPeripheralConnection, (any Error)?) -> Void
    /// Invoked when the bond probe asks for a reconnect (the in-place bond
    /// wait ran past its bound while the pairing dialog was still open).
    /// Injected by ``GarminBLECentral`` at start; returns whether the
    /// reconnect was granted — when denied (the one-per-device gate is
    /// already consumed) the connection keeps waiting in place.
    private let onBondReconnectRequested: (GarminPeripheralConnection) -> Bool
    private var transport: GarminPeripheralTransport?
    private let logger = SyncLogger(category: "ble")
    /// Serial delegate queue injected by ``GarminBLECentral``. Every retry or
    /// backoff timer is scheduled on it via `asyncAfter`, so all pairing-retry
    /// state below keeps the single-writer confinement documented on
    /// ``GarminBLECentral``.
    private let delegateQueue: DispatchQueue
    /// Whether notifications are enabled on the receive characteristic.
    private var notificationsReady = false
    /// The receive characteristic selected at discovery, for notify retries.
    private weak var receiveCharacteristic: CBCharacteristic?
    private var receiveCharacteristicUUID: UUID?
    /// Whether a close-all-services write issued by ``maybeIssueCloseAllWrite()``
    /// is outstanding (the GFDI handle is not registered yet). Single-flight
    /// guard against duplicate close-all-services writes.
    private var closeAllWriteInFlight = false
    /// Whether a close-all-services write retry is scheduled or deferred
    /// because notifications are not ready yet.
    private var closeAllWriteRetryPending = false
    /// Invalidates stale close-all-services retry timers: bumped whenever a
    /// write is issued or the write operation settles.
    private var closeAllWriteRetryGeneration = 0
    /// Per-operation retry budgets for the pairing handshake.
    private var pairingRetryState = PairingRetryState()
    /// The bond-trigger probe state machine, active from characteristic
    /// discovery until the probe resolves (bond established, no protected
    /// characteristic found, or failure).
    private var bondProbe: BondProbeState?
    /// The characteristic the current probe read targets.
    private weak var probeTarget: CBCharacteristic?
    /// Invalidates stale bond-wait retry timers: bumped whenever a probe
    /// read is issued or the probe settles. Mirrors
    /// ``closeAllWriteRetryGeneration``.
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
        // Discover every service the watch exposes, not just GFDI: the
        // on-device probe needs the full GATT map to identify characteristics
        // outside GFDI (e.g. pairing-trigger characteristics).
        peripheral.discoverServices(nil)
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

    /// Full property set of a GATT characteristic, as a stable
    /// comma-separated string. The encryption-required flags matter most:
    /// they identify the characteristic whose access forces the iOS bond.
    private func describe(_ properties: CBCharacteristicProperties) -> String {
        [
            (CBCharacteristicProperties.broadcast, "broadcast"),
            (CBCharacteristicProperties.read, "read"),
            (CBCharacteristicProperties.writeWithoutResponse, "writeWithoutResponse"),
            (CBCharacteristicProperties.write, "write"),
            (CBCharacteristicProperties.notify, "notify"),
            (CBCharacteristicProperties.indicate, "indicate"),
            (CBCharacteristicProperties.authenticatedSignedWrites, "authenticatedSignedWrites"),
            (CBCharacteristicProperties.extendedProperties, "extendedProperties"),
            (CBCharacteristicProperties.notifyEncryptionRequired, "notifyEncryptionRequired"),
            (CBCharacteristicProperties.indicateEncryptionRequired, "indicateEncryptionRequired"),
        ]
        .filter { properties.contains($0.0) }
        .map(\.1)
        .joined(separator: ",")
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

    /// Re-issues the notify-enable on the receive characteristic (retry timer).
    /// Must run on ``delegateQueue``.
    private func retryNotifications() {
        guard let receive = receiveCharacteristic else { return }
        logger.log(
            "pairing-retry identifier=\(identifier.shortLogHash) " +
                "operation=notifications event=retrying-setNotifyValue"
        )
        peripheral.setNotifyValue(true, for: receive)
    }

    /// Issues the close-all-services write once, single-flight.
    ///
    /// Guards: no GFDI handle yet, no close-all-services write outstanding,
    /// and notifications ready — a write issued while notifications are down
    /// would have its closeAllResponse lost. When notifications are not ready
    /// the retry stays pending; the notify-ready nudge re-issues it.
    /// Must run on ``delegateQueue``.
    private func maybeIssueCloseAllWrite() {
        guard communicator?.hasGFDIHandle == false else { return }
        guard !closeAllWriteInFlight else { return }
        guard notificationsReady else {
            logger.log(
                "pairing-retry identifier=\(identifier.shortLogHash) operation=closeAllServicesWrite " +
                    "event=deferred reason=notifications-not-ready"
            )
            return
        }
        guard let transport else { return }
        closeAllWriteInFlight = true
        closeAllWriteRetryPending = false
        // The issued write supersedes any pending retry timer.
        closeAllWriteRetryGeneration += 1
        logger.log(
            "pairing-retry identifier=\(identifier.shortLogHash) operation=closeAllServicesWrite " +
                "event=write-issued attempts=\(pairingRetryState.attempts(for: .closeAllServicesWrite))"
        )
        transport.write(HandleManagementMessage.closeAllServices())
    }

    /// Handles a ``PairingRetryAction`` from the retry state machine: schedules
    /// the retry on ``delegateQueue`` (preserving single-writer confinement) or
    /// reports the failure through ``onPairingError``. Must run on
    /// ``delegateQueue``.
    private func handlePairingRetryAction(
        _ action: PairingRetryAction,
        operation: PairingRetryOperation,
        error: (any Error)?
    ) {
        switch action {
        case .retry(_, let delay):
            logger.log(
                "pairing-retry identifier=\(identifier.shortLogHash) operation=\(Self.describe(operation)) " +
                    "event=retry-scheduled delay=\(delay)s " +
                    "attempts=\(pairingRetryState.attempts(for: operation))"
            )
            let generation = closeAllWriteRetryGeneration
            delegateQueue.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                switch operation {
                case .notifications:
                    self.retryNotifications()
                case .closeAllServicesWrite:
                    // A stale timer (superseded by an issued write or a
                    // settled operation) must not issue another write.
                    guard generation == self.closeAllWriteRetryGeneration else { return }
                    self.maybeIssueCloseAllWrite()
                }
            }
        case .failed(let reason):
            logger.log(
                "pairing-retry identifier=\(identifier.shortLogHash) operation=\(Self.describe(operation)) " +
                    "event=failed reason=\(reason) " +
                    "attempts=\(pairingRetryState.attempts(for: operation))"
            )
            onPairingError(self, error)
        case .deadlineExceeded:
            logger.log(
                "pairing-retry identifier=\(identifier.shortLogHash) operation=\(Self.describe(operation)) " +
                    "event=deadline-exceeded " +
                    "attempts=\(pairingRetryState.attempts(for: operation))"
            )
            onPairingError(self, error)
        case .completed, .ignored:
            break
        }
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
            // bond, so the handshake starts directly. The PairingRetryState
            // safety net covers a watch that protects its writes only.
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
            event = .readSucceeded(characteristic: characteristicUUID, value: [UInt8](value))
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

    private static func describe(_ operation: PairingRetryOperation) -> String {
        switch operation {
        case .notifications(let characteristic):
            return "notifications(characteristic=\(characteristic))"
        case .closeAllServicesWrite:
            return "closeAllServicesWrite"
        }
    }

    private static func describe(_ action: PairingRetryAction) -> String {
        switch action {
        case .retry(let operation, let delay):
            return "retry(\(describe(operation)), delay=\(delay)s)"
        case .completed:
            return "completed"
        case .failed(let reason):
            return "failed(\(reason))"
        case .deadlineExceeded:
            return "deadlineExceeded"
        case .ignored:
            return "ignored"
        }
    }
}

extension GarminPeripheralConnection: CBPeripheralDelegate {
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let serviceCBUUID = CBUUIDBridge.cbUUID(GarminML.service)
        // Log every service the watch exposes so the on-device probe sees the
        // full GATT map, not just the GFDI service we operate on.
        for service in peripheral.services ?? [] {
            logger.log(
                "didDiscoverServices identifier=\(peripheral.identifier.shortLogHash) service=\(service.uuid) " +
                    "gfdi=\(service.uuid == serviceCBUUID)"
            )
        }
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
        // Discover characteristics for every service so non-GFDI services are
        // logged too; CoreBluetooth does not populate characteristics without
        // explicit discovery.
        for discoveredService in peripheral.services ?? [] {
            peripheral.discoverCharacteristics(nil, for: discoveredService)
        }
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        // Non-GFDI services: log what they expose, then stay out of the
        // pairing/handshake path entirely.
        if service.uuid != CBUUIDBridge.cbUUID(GarminML.service) {
            let characteristics = service.characteristics ?? []
            for characteristic in characteristics {
                logger.log(
                    "didDiscoverCharacteristics identifier=\(peripheral.identifier.shortLogHash) " +
                        "service=\(service.uuid) characteristic=\(CBUUIDBridge.uuid(characteristic.uuid)) " +
                        "properties=\(describe(characteristic.properties)) error=\(describe(error))"
                )
            }
            logger.log(
                "didDiscoverCharacteristics identifier=\(peripheral.identifier.shortLogHash) " +
                    "service=\(service.uuid) count=\(characteristics.count) gfdi=false " +
                    "error=\(describe(error))"
            )
            return
        }
        let characteristics = service.characteristics ?? []
        var notifiable: Set<UUID> = []
        var writable: Set<UUID> = []
        for characteristic in characteristics {
            let uuid = CBUUIDBridge.uuid(characteristic.uuid)
            // Log every discovered characteristic with its full property set
            // so an on-device probe can identify which characteristic
            // requires an encrypted link (and thus triggers the bond).
            logger.log(
                "didDiscoverCharacteristics identifier=\(peripheral.identifier.shortLogHash) characteristic=\(uuid) " +
                    "properties=\(describe(characteristic.properties))"
            )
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
        receiveCharacteristic = receive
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
        let operation = PairingRetryOperation.notifications(characteristic: characteristicUUID)
        if error == nil {
            notificationsReady = true
            let action = pairingRetryState.record(operation: operation, outcome: .success)
            logger.log(
                "pairing-retry identifier=\(identifier.shortLogHash) operation=\(Self.describe(operation)) " +
                    "event=notify-ready action=\(Self.describe(action)) " +
                    "attempts=\(pairingRetryState.attempts(for: operation))"
            )
            // Nudge rule: with notifications ready, a pending or outstanding
            // close-all-services write is issued once (single-flight guarded),
            // so a retry deferred while notifications were down is not lost.
            if communicator?.hasGFDIHandle == false && (closeAllWriteInFlight || closeAllWriteRetryPending) {
                logger.log(
                    "pairing-retry identifier=\(identifier.shortLogHash) " +
                        "operation=closeAllServicesWrite event=nudge"
                )
                maybeIssueCloseAllWrite()
            }
        } else if isInsufficientSecurity(error) {
            logger.log(
                "pairing-retry identifier=\(identifier.shortLogHash) operation=\(Self.describe(operation)) " +
                    "event=insufficient-security error=\(describe(error)) " +
                    "attempts=\(pairingRetryState.attempts(for: operation))"
            )
            let action = pairingRetryState.record(operation: operation, outcome: .insufficientSecurity)
            handlePairingRetryAction(action, operation: operation, error: error)
        }
        // Other errors keep the existing log-only behavior.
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
            if communicator?.hasGFDIHandle == false {
                // The close-all-services write was acked before the GFDI handle
                // was registered. A registerService ack can land here too while
                // the register response is in flight; the retry state absorbs
                // it as a duplicate callback.
                closeAllWriteInFlight = false
                closeAllWriteRetryPending = false
                closeAllWriteRetryGeneration += 1
                let operation = PairingRetryOperation.closeAllServicesWrite
                let action = pairingRetryState.record(operation: operation, outcome: .success)
                logger.log(
                    "pairing-retry identifier=\(identifier.shortLogHash) operation=closeAllServicesWrite " +
                        "characteristic=\(CBUUIDBridge.uuid(characteristic.uuid)) event=write-acked " +
                        "action=\(Self.describe(action)) attempts=\(pairingRetryState.attempts(for: operation))"
                )
            }
        } else if communicator?.hasGFDIHandle == false, isInsufficientSecurity(error) {
            // Insufficient authentication on the setup write: iOS is pairing
            // (or finishes pairing) here. Clear the transport's write state
            // FIRST so the retry can be enqueued, then feed the retry state.
            transport.handleWriteFailed()
            closeAllWriteInFlight = false
            closeAllWriteRetryPending = false
            closeAllWriteRetryGeneration += 1
            let operation = PairingRetryOperation.closeAllServicesWrite
            logger.log(
                "pairing-retry identifier=\(identifier.shortLogHash) operation=closeAllServicesWrite " +
                    "characteristic=\(CBUUIDBridge.uuid(characteristic.uuid)) event=insufficient-security " +
                    "error=\(describe(error)) attempts=\(pairingRetryState.attempts(for: operation))"
            )
            let action = pairingRetryState.record(operation: operation, outcome: .insufficientSecurity)
            if case .retry = action {
                closeAllWriteRetryPending = true
            }
            handlePairingRetryAction(action, operation: operation, error: error)
        } else {
            // The initial setup write (the communicator's close-all-services
            // write) fails when the system pair request was declined or
            // encryption cannot be established; no GFDI handle exists yet at
            // that point. Report it so the pairing flow surfaces the failure
            // instead of waiting out the timeout. Writes after GFDI ready
            // are unaffected. Other errors keep this immediate behavior.
            if communicator?.hasGFDIHandle == false {
                onPairingError(self, error)
            }
            transport.handleWriteFailed()
        }
    }
}
#endif
