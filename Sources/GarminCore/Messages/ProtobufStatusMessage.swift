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

public struct ProtobufStatusMessage: GFDIMessage, Equatable, Sendable {
    public enum ChunkStatus: UInt8, CaseIterable, Sendable {
        case kept = 0
        case discarded = 1

        public init?(code: UInt8) {
            self.init(rawValue: code)
        }
    }

    public enum StatusCode: Int, CaseIterable, Sendable {
        case noError = 0
        case unknownRequestId = 100
        case duplicatePacket = 101
        case missingPacket = 102
        case exceededTotalProtobufLength = 103
        case protobufParseError = 200
        case unknown = 201

        public init?(code: Int) {
            self.init(rawValue: code)
        }
    }

    public let garminMessage: GarminMessageId?
    public let originalMessage: GarminMessageId?
    public let status: GFDIStatus
    public let requestId: UInt16
    public let dataOffset: UInt32
    public let chunkStatus: ChunkStatus?
    public let statusCode: StatusCode?
    public let sendOutgoing: Bool

    init(
        originalMessage: GarminMessageId?,
        status: GFDIStatus,
        requestId: UInt16,
        dataOffset: UInt32,
        chunkStatus: ChunkStatus?,
        statusCode: StatusCode?,
        sendOutgoing: Bool
    ) {
        garminMessage = .response
        self.originalMessage = originalMessage
        self.status = status
        self.requestId = requestId
        self.dataOffset = dataOffset
        self.chunkStatus = chunkStatus
        self.statusCode = statusCode
        self.sendOutgoing = sendOutgoing
    }

    public static func acknowledgement(
        for originalMessage: GarminMessageId,
        requestId: UInt16,
        dataOffset: UInt32
    ) -> ProtobufStatusMessage {
        ProtobufStatusMessage(
            originalMessage: originalMessage,
            status: .ack,
            requestId: requestId,
            dataOffset: dataOffset,
            chunkStatus: .kept,
            statusCode: .noError,
            sendOutgoing: true
        )
    }

    /// The ack sent for an unprocessable incoming protobuf Smart: the chunk
    /// is discarded and the request id is unknown to the watch (AC-9).
    public static func discardedAcknowledgement(
        for originalMessage: GarminMessageId,
        requestId: UInt16,
        dataOffset: UInt32
    ) -> ProtobufStatusMessage {
        ProtobufStatusMessage(
            originalMessage: originalMessage,
            status: .ack,
            requestId: requestId,
            dataOffset: dataOffset,
            chunkStatus: .discarded,
            statusCode: .unknownRequestId,
            sendOutgoing: true
        )
    }

    public var isOK: Bool {
        status == .ack && chunkStatus == .kept && statusCode == .noError
    }

    public var outgoingMessage: [UInt8]? {
        sendOutgoing ? packet : nil
    }

    public var packet: [UInt8] {
        var writer = MessageWriter()
        writer.writeShort(originalMessage?.rawValue ?? 0)
        writer.writeByte(status.rawValue)
        writer.writeShort(requestId)
        writer.writeInt(dataOffset)
        writer.writeByte(chunkStatus?.rawValue ?? 0)
        writer.writeByte(UInt8(statusCode?.rawValue ?? 0))
        return GFDIEnvelope.build(messageType: GarminMessageId.response.rawValue, body: writer.bytes)
    }

    static func parseIncoming(
        _ reader: inout MessageReader,
        originalMessage: GarminMessageId?
    ) throws -> ProtobufStatusMessage {
        let statusCodeByte = try reader.readByte()
        guard let status = GFDIStatus(code: statusCodeByte) else {
            throw GFDIParseError.unknownStatusCode(statusCodeByte)
        }
        let requestId = try reader.readShort()
        let dataOffset = try reader.readInt()
        let chunkStatus = ChunkStatus(code: try reader.readByte())
        let protobufStatusCode = StatusCode(code: Int(try reader.readByte()))
        return ProtobufStatusMessage(
            originalMessage: originalMessage,
            status: status,
            requestId: requestId,
            dataOffset: dataOffset,
            chunkStatus: chunkStatus,
            statusCode: protobufStatusCode,
            sendOutgoing: false
        )
    }
}
