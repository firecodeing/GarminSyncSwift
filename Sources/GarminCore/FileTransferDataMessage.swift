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

public struct FileTransferDataMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let payload: [UInt8]
    public let dataOffset: UInt32
    public let crc: UInt16
    public let sendOutgoing: Bool

    init(payload: [UInt8], dataOffset: UInt32, crc: UInt16, sendOutgoing: Bool) {
        garminMessage = .fileTransferData
        self.payload = payload
        self.dataOffset = dataOffset
        self.crc = crc
        self.sendOutgoing = sendOutgoing
    }

    init(payload: [UInt8], dataOffset: UInt32, crc: UInt16) {
        self.init(payload: payload, dataOffset: dataOffset, crc: crc, sendOutgoing: true)
    }

    public var ackBytestream: [UInt8]? {
        sendOutgoing ? nil : FileTransferDataStatusMessage.acknowledgement(
            dataOffset: dataOffset &+ UInt32(payload.count)
        ).packet
    }

    public var outgoingMessage: [UInt8]? {
        sendOutgoing ? packet : nil
    }

    public var packet: [UInt8] {
        var writer = MessageWriter()
        writer.writeShort(GarminMessageId.fileTransferData.rawValue)
        writer.writeByte(0)
        writer.writeShort(crc)
        writer.writeInt(dataOffset)
        writer.writeBytes(payload)
        return GFDIEnvelope.build(messageType: GarminMessageId.fileTransferData.rawValue, body: writer.bytes)
    }

    static func parseIncoming(_ reader: inout MessageReader) throws -> FileTransferDataMessage {
        _ = try reader.readByte()
        let crc = try reader.readShort()
        let dataOffset = try reader.readInt()
        let payload = try reader.readBytes(reader.remaining)
        return FileTransferDataMessage(
            payload: payload,
            dataOffset: dataOffset,
            crc: crc,
            sendOutgoing: false
        )
    }
}
