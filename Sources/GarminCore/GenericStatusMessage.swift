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

public struct GenericStatusMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let originalMessage: GarminMessageId?
    public let originalMessageId: UInt16
    public let status: GFDIStatus
    public let sendOutgoing: Bool

    init(originalMessage: GarminMessageId?, status: GFDIStatus, sendOutgoing: Bool) {
        garminMessage = .response
        self.originalMessage = originalMessage
        originalMessageId = originalMessage?.rawValue ?? 0
        self.status = status
        self.sendOutgoing = sendOutgoing
    }

    init(originalMessageId: UInt16, status: GFDIStatus, sendOutgoing: Bool) {
        garminMessage = .response
        originalMessage = GarminMessageId(rawValue: originalMessageId)
        self.originalMessageId = originalMessageId
        self.status = status
        self.sendOutgoing = sendOutgoing
    }

    public static func acknowledgement(for originalMessage: GarminMessageId) -> GenericStatusMessage {
        GenericStatusMessage(originalMessage: originalMessage, status: .ack, sendOutgoing: true)
    }

    public var outgoingMessage: [UInt8]? {
        sendOutgoing ? packet : nil
    }

    public var packet: [UInt8] {
        GFDIEnvelope.build(messageType: GarminMessageId.response.rawValue, body: body)
    }

    private var body: [UInt8] {
        var writer = MessageWriter()
        writer.writeShort(originalMessageId)
        writer.writeByte(status.rawValue)
        return writer.bytes
    }

    static func parseIncoming(_ reader: inout MessageReader) throws -> GenericStatusMessage {
        let originalMessageId = try reader.readShort()
        let statusCode = try reader.readByte()
        guard let status = GFDIStatus(code: statusCode) else {
            throw GFDIParseError.unknownStatusCode(statusCode)
        }
        return GenericStatusMessage(originalMessageId: originalMessageId, status: status, sendOutgoing: false)
    }
}
