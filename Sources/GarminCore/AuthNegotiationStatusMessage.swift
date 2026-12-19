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

public struct AuthNegotiationStatusMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let originalMessage: GarminMessageId?
    public let status: GFDIStatus
    public let negotiationStatus: AuthNegotiationStatus
    public let unknown: UInt8
    public let flags: AuthFlags
    public let sendOutgoing: Bool

    init(
        originalMessage: GarminMessageId?,
        status: GFDIStatus,
        negotiationStatus: AuthNegotiationStatus,
        unknown: UInt8,
        flags: AuthFlags,
        sendOutgoing: Bool
    ) {
        garminMessage = .response
        self.originalMessage = originalMessage
        self.status = status
        self.negotiationStatus = negotiationStatus
        self.unknown = unknown
        self.flags = flags
        self.sendOutgoing = sendOutgoing
    }

    public var outgoingMessage: [UInt8]? {
        sendOutgoing ? packet : nil
    }

    public var packet: [UInt8] {
        var writer = MessageWriter()
        writer.writeShort(originalMessage?.rawValue ?? 0)
        writer.writeByte(status.rawValue)
        writer.writeByte(negotiationStatus.rawValue)
        writer.writeByte(unknown)
        writer.writeInt(flags.wireValue)
        return GFDIEnvelope.build(messageType: GarminMessageId.response.rawValue, body: writer.bytes)
    }

    static func parseIncoming(
        _ reader: inout MessageReader,
        originalMessage: GarminMessageId?
    ) throws -> AuthNegotiationStatusMessage {
        let statusCode = try reader.readByte()
        guard let status = GFDIStatus(code: statusCode) else {
            throw GFDIParseError.unknownStatusCode(statusCode)
        }
        let negotiationStatusCode = try reader.readByte()
        guard let negotiationStatus = AuthNegotiationStatus(rawValue: negotiationStatusCode) else {
            throw GFDIParseError.unknownStatusCode(negotiationStatusCode)
        }
        let unknown = try reader.readByte()
        let flags = AuthFlags(wireValue: try reader.readInt())
        return AuthNegotiationStatusMessage(
            originalMessage: originalMessage,
            status: status,
            negotiationStatus: negotiationStatus,
            unknown: unknown,
            flags: flags,
            sendOutgoing: false
        )
    }
}
