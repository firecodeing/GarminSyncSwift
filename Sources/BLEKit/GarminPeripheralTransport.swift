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
import os

public final class GarminPeripheralTransport: CommunicatorTransport {
    private static let logger = Logger(subsystem: "com.garminsync.GarminSyncIos", category: "transport")
    private weak var peripheral: CBPeripheral?
    private let receiveCharacteristic: CBCharacteristic
    private let transmitCharacteristic: CBCharacteristic
    private let writeType: CBCharacteristicWriteType
    /// Serializes the write state. Writers come from several queues: the app
    /// for GFDI messages, the BLE callback queue for MLR re-acks, and the MLR
    /// timer queue for deferred acks and retransmissions — an unsynchronized
    /// queue here silently drops packets mid-session.
    private let writeQueue = DispatchQueue(label: "com.garminsync.transport.writes")
    private var pendingWrites: [Data] = []
    private var awaitingWriteResponse = false

    init(
        peripheral: CBPeripheral,
        receive: CBCharacteristic,
        transmit: CBCharacteristic,
        writeType: CBCharacteristicWriteType
    ) {
        self.peripheral = peripheral
        receiveCharacteristic = receive
        transmitCharacteristic = transmit
        self.writeType = writeType
    }

    public func write(_ data: [UInt8]) {
        let packet = Data(data)
        writeQueue.async { [weak self] in
            guard let self else { return }
            self.pendingWrites.append(packet)
            Self.logger.debug("transport: enqueue \(packet.count)B \(Self.hexPreview(packet))")
            self.flush()
        }
    }

    public func enableNotifications(for characteristic: UUID) {
        guard let peripheral, CBUUIDBridge.cbUUID(characteristic) == receiveCharacteristic.uuid else { return }
        peripheral.setNotifyValue(true, for: receiveCharacteristic)
    }

    var transmitCBUUID: CBUUID {
        transmitCharacteristic.uuid
    }

    func handleReadyToWrite() {
        writeQueue.async { [weak self] in
            self?.flush()
        }
    }

    func handleWriteCompleted() {
        writeQueue.async { [weak self] in
            self?.awaitingWriteResponse = false
            self?.flush()
        }
    }

    func handleWriteFailed() {
        writeQueue.async { [weak self] in
            self?.awaitingWriteResponse = false
            self?.pendingWrites.removeAll()
        }
    }

    /// Must run on ``writeQueue``.
    private func flush() {
        guard let peripheral else {
            pendingWrites.removeAll()
            return
        }
        if writeType == .withoutResponse {
            guard !pendingWrites.isEmpty else { return }
            guard peripheral.canSendWriteWithoutResponse else {
                Self.logger
                    .log("transport: canSendWriteWithoutResponse=false, \(self.pendingWrites.count) packet(s) queued")
                return
            }
            while !pendingWrites.isEmpty, peripheral.canSendWriteWithoutResponse {
                let packet = pendingWrites.removeFirst()
                Self.logger.debug("transport: write \(packet.count)B \(Self.hexPreview(packet))")
                peripheral.writeValue(packet, for: transmitCharacteristic, type: .withoutResponse)
            }
        } else {
            writeNextWithResponse()
        }
    }

    private static func hexPreview(_ data: Data, limit: Int = 12) -> String {
        let bytes = data.prefix(limit).map { String(format: "%02x", $0) }
        let suffix = data.count > limit ? "… (\(data.count)B)" : ""
        return bytes.joined(separator: "") + suffix
    }

    private func writeNextWithResponse() {
        guard let peripheral, !awaitingWriteResponse, !pendingWrites.isEmpty else { return }
        let packet = pendingWrites.removeFirst()
        Self.logger.debug("transport: write-with-response \(packet.count)B \(Self.hexPreview(packet))")
        awaitingWriteResponse = true
        peripheral.writeValue(packet, for: transmitCharacteristic, type: .withResponse)
    }
}
#endif
