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

public struct AuthNegotiationMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let unknown: UInt8
    public let requestedFlags: AuthFlags
    public let statusMessage: AuthNegotiationStatusMessage

    init(garminMessage: GarminMessageId?, unknown: UInt8, requestedFlags: AuthFlags) {
        self.garminMessage = garminMessage
        self.unknown = unknown
        self.requestedFlags = requestedFlags
        statusMessage = AuthNegotiationStatusMessage(
            originalMessage: garminMessage,
            status: .ack,
            negotiationStatus: .guessOK,
            unknown: unknown,
            flags: requestedFlags,
            sendOutgoing: true
        )
    }

    public var ackBytestream: [UInt8]? {
        statusMessage.outgoingMessage
    }

    static func parseIncoming(
        _ reader: inout MessageReader,
        garminMessage: GarminMessageId?
    ) throws -> AuthNegotiationMessage {
        let unknown = try reader.readByte()
        let flags = AuthFlags(wireValue: try reader.readInt())
        return AuthNegotiationMessage(garminMessage: garminMessage, unknown: unknown, requestedFlags: flags)
    }
}
