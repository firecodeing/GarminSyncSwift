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

public struct FileTransferDataStatusMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let originalMessage: GarminMessageId?
    public let status: GFDIStatus
    public let transferStatus: TransferStatus?
    public let dataOffset: UInt32
    public let sendOutgoing: Bool

    init(
        originalMessage: GarminMessageId?,
        status: GFDIStatus,
        transferStatus: TransferStatus?,
        dataOffset: UInt32,
        sendOutgoing: Bool
    ) {
        garminMessage = .response
        self.originalMessage = originalMessage
        self.status = status
        self.transferStatus = transferStatus
        self.dataOffset = dataOffset
        self.sendOutgoing = sendOutgoing
    }

    init(status: GFDIStatus, transferStatus: TransferStatus?, dataOffset: UInt32, sendOutgoing: Bool) {
        self.init(
            originalMessage: .fileTransferData,
            status: status,
            transferStatus: transferStatus,
            dataOffset: dataOffset,
            sendOutgoing: sendOutgoing
        )
    }

    static func acknowledgement(dataOffset: UInt32) -> FileTransferDataStatusMessage {
        FileTransferDataStatusMessage(
            status: .ack,
            transferStatus: .ok,
            dataOffset: dataOffset,
            sendOutgoing: true
        )
    }

    public var canProceed: Bool {
        status == .ack && transferStatus == .ok
    }

    public var outgoingMessage: [UInt8]? {
        sendOutgoing ? packet : nil
    }

    public var packet: [UInt8] {
        var writer = MessageWriter()
        writer.writeShort(originalMessage?.rawValue ?? 0)
        writer.writeByte(status.rawValue)
        writer.writeByte(transferStatus?.rawValue ?? 0)
        writer.writeInt(dataOffset)
        return GFDIEnvelope.build(messageType: GarminMessageId.response.rawValue, body: writer.bytes)
    }

    static func parseIncoming(
        _ reader: inout MessageReader,
        originalMessage: GarminMessageId?
    ) throws -> FileTransferDataStatusMessage {
        let statusCode = try reader.readByte()
        guard let status = GFDIStatus(code: statusCode) else {
            throw GFDIParseError.unknownStatusCode(statusCode)
        }
        guard status == .ack else {
            return FileTransferDataStatusMessage(
                originalMessage: originalMessage,
                status: status,
                transferStatus: nil,
                dataOffset: 0,
                sendOutgoing: false
            )
        }
        let transferStatusCode = try reader.readByte()
        guard let transferStatus = TransferStatus(rawValue: transferStatusCode) else {
            throw GFDIParseError.unknownStatusCode(transferStatusCode)
        }
        let dataOffset = try reader.readInt()
        return FileTransferDataStatusMessage(
            originalMessage: originalMessage,
            status: status,
            transferStatus: transferStatus,
            dataOffset: dataOffset,
            sendOutgoing: false
        )
    }
}
