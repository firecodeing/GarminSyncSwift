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

public struct ProtobufMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let requestId: UInt16
    public let dataOffset: UInt32
    public let totalProtobufLength: UInt32
    public let protobufDataLength: UInt32
    public let messageBytes: [UInt8]
    public let sendOutgoing: Bool

    public init(
        garminMessage: GarminMessageId,
        requestId: UInt16,
        dataOffset: UInt32,
        totalProtobufLength: UInt32,
        messageBytes: [UInt8]
    ) {
        self.garminMessage = garminMessage
        self.requestId = requestId
        self.dataOffset = dataOffset
        self.totalProtobufLength = totalProtobufLength
        protobufDataLength = UInt32(messageBytes.count)
        self.messageBytes = messageBytes
        sendOutgoing = true
    }

    public var isChunked: Bool {
        totalProtobufLength != protobufDataLength
    }

    public var isComplete: Bool {
        dataOffset == 0 && !isChunked
    }

    public var outgoingMessage: [UInt8]? {
        sendOutgoing ? packet : nil
    }

    public var packet: [UInt8] {
        var writer = MessageWriter()
        writer.writeShort(requestId)
        writer.writeInt(dataOffset)
        writer.writeInt(totalProtobufLength)
        writer.writeInt(protobufDataLength)
        writer.writeBytes(messageBytes)
        return GFDIEnvelope.build(messageType: garminMessage?.rawValue ?? 0, body: writer.bytes)
    }

    public var ackBytestream: [UInt8]? {
        guard !sendOutgoing, let originalMessage = garminMessage else { return nil }
        // Always answer with a protobuf status ack, even for complete
        // messages: the test watch firmware does not accept the generic
        // status ack for complete protobuf messages (the battery response
        // is retransmitted until the transfer session aborts), while it
        // accepts this format for chunks.
        return ProtobufStatusMessage.acknowledgement(
            for: originalMessage,
            requestId: requestId,
            dataOffset: dataOffset
        ).packet
    }

    static func parseIncoming(_ reader: inout MessageReader, garminMessage: GarminMessageId) throws -> ProtobufMessage {
        let requestId = try reader.readShort()
        let dataOffset = try reader.readInt()
        let totalProtobufLength = try reader.readInt()
        let protobufDataLength = try reader.readInt()
        let messageBytes = try reader.readBytes(Int(protobufDataLength))
        return ProtobufMessage(
            garminMessage: garminMessage,
            requestId: requestId,
            dataOffset: dataOffset,
            totalProtobufLength: totalProtobufLength,
            messageBytes: messageBytes,
            sendOutgoing: false
        )
    }

    init(
        garminMessage: GarminMessageId,
        requestId: UInt16,
        dataOffset: UInt32,
        totalProtobufLength: UInt32,
        messageBytes: [UInt8],
        sendOutgoing: Bool
    ) {
        self.garminMessage = garminMessage
        self.requestId = requestId
        self.dataOffset = dataOffset
        self.totalProtobufLength = totalProtobufLength
        protobufDataLength = UInt32(messageBytes.count)
        self.messageBytes = messageBytes
        self.sendOutgoing = sendOutgoing
    }
}
