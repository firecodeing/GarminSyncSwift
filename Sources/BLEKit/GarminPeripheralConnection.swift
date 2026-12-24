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

    init(
        peripheral: CBPeripheral,
        delegateQueue: DispatchQueue,
        onGFDIPacket: @escaping ([UInt8]) -> Void,
        onReady: @escaping (GarminPeripheralConnection) -> Void,
        onPairingError: @escaping (GarminPeripheralConnection, (any Error)?) -> Void
    ) {
        self.peripheral = peripheral
        self.delegateQueue = delegateQueue
        self.onGFDIPacket = onGFDIPacket
        self.onReady = onReady
        self.onPairingError = onPairingError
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
        communicator.start(discovered: discovered)
        logger.log("onReady identifier=\(identifier.shortLogHash)")
        onReady(self)
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard error == nil, let value = characteristic.value else { return }
        // Log every incoming frame before routing: data arriving while no
        // communicator is attached (silently dropped by the optional chaining
        // below) stays visible in the on-device probe logs.
        logger.debug(
            "didUpdateValueFor identifier=\(peripheral.identifier.shortLogHash) " +
                "characteristic=\(CBUUIDBridge.uuid(characteristic.uuid)) bytes=\(value.count) " +
                "hex=\(Self.hexPreview([UInt8](value))) communicator=\(communicator == nil ? "nil" : "active")"
        )
        communicator?.didReceive(from: CBUUIDBridge.uuid(characteristic.uuid), [UInt8](value))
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
