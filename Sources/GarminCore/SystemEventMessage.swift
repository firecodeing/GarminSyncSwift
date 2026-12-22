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

public struct SystemEventMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let eventType: SystemEventType
    public let value: String?

    public init(eventType: SystemEventType, value: String?) {
        garminMessage = .systemEvent
        self.eventType = eventType
        self.value = value
    }

    public var outgoingMessage: [UInt8]? {
        packet
    }

    public var packet: [UInt8] {
        var writer = MessageWriter()
        writer.writeShort(GarminMessageId.systemEvent.rawValue)
        writer.writeByte(eventType.rawValue)
        if let value {
            try? writer.writeString(value)
        } else {
            writer.writeByte(0)
        }
        return GFDIEnvelope.build(messageType: GarminMessageId.systemEvent.rawValue, body: writer.bytes)
    }
}
