/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift port for garmin_sync_ios.

 This file is part of Gadgetbridge, ported under the terms of the
 GNU Affero General Public License as published by the Free Software
 Foundation, either version 3 of the License, or (at your option) any
 later version.

 This program is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU Affero General Public License for more details.

 You should have received a copy of the GNU Affero General Public License
 along with this program.  If not, see <https://www.gnu.org/licenses/>. */

#if canImport(CoreBluetooth)
@preconcurrency import CoreBluetooth
import GarminCore

@MainActor
public final class GarminPeripheralConnection: NSObject {
    public let peripheral: CBPeripheral
    public private(set) var communicator: CommunicatorV2?
    private let onGFDIPacket: ([UInt8]) -> Void
    private let onReady: (GarminPeripheralConnection) -> Void
    private var transport: GarminPeripheralTransport?

    init(
        peripheral: CBPeripheral,
        onGFDIPacket: @escaping ([UInt8]) -> Void,
        onReady: @escaping (GarminPeripheralConnection) -> Void
    ) {
        self.peripheral = peripheral
        self.onGFDIPacket = onGFDIPacket
        self.onReady = onReady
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
        peripheral.discoverServices([CBUUIDBridge.cbUUID(GarminML.service)])
    }
}

extension GarminPeripheralConnection: @preconcurrency CBPeripheralDelegate {
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let serviceCBUUID = CBUUIDBridge.cbUUID(GarminML.service)
        guard let service = peripheral.services?.first(where: { $0.uuid == serviceCBUUID }) else { return }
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
        guard let pair = discovered.selectPair() else { return }
        let receive = characteristics.first { $0.uuid == CBUUIDBridge.cbUUID(pair.receive) }
        let transmit = characteristics.first { $0.uuid == CBUUIDBridge.cbUUID(pair.transmit) }
        guard let receive, let transmit else { return }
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
        if error == nil {
            transport.handleWriteCompleted()
        } else {
            transport.handleWriteFailed()
        }
    }
}
#endif
