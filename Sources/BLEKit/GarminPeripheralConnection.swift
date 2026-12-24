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
    /// registered (typically the user declined the iOS system pair prompt).
    /// Set at init by ``GarminBLECentral``; invoked on the delegate queue
    /// before the write failure is handed to the transport.
    private let onPairingError: (GarminPeripheralConnection, (any Error)?) -> Void
    private var transport: GarminPeripheralTransport?
    private let logger = SyncLogger(category: "ble")

    init(
        peripheral: CBPeripheral,
        onGFDIPacket: @escaping ([UInt8]) -> Void,
        onReady: @escaping (GarminPeripheralConnection) -> Void,
        onPairingError: @escaping (GarminPeripheralConnection, (any Error)?) -> Void
    ) {
        self.peripheral = peripheral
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
        peripheral.discoverServices([CBUUIDBridge.cbUUID(GarminML.service)])
    }

    private func describe(_ error: Error?) -> String {
        error?.localizedDescription ?? "none"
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
        communicator?.didReceive(from: CBUUIDBridge.uuid(characteristic.uuid), [UInt8](value))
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
            // instead of waiting out the timeout. Writes after GFDI ready
            // are unaffected.
            if communicator?.hasGFDIHandle == false {
                onPairingError(self, error)
            }
            transport.handleWriteFailed()
        }
    }
}
#endif
