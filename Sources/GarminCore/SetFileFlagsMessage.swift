/*  Copyright (C) 2024-2026 Daniele Gobbetti, Vadim Radu, Thomas Kuehne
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

public struct SetFileFlagsMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let fileIndex: UInt16
    public let flags: FileFlags

    init(fileIndex: UInt16, flags: FileFlags) {
        garminMessage = .setFileFlag
        self.fileIndex = fileIndex
        self.flags = flags
    }

    public var outgoingMessage: [UInt8]? {
        packet
    }

    public var packet: [UInt8] {
        var writer = MessageWriter()
        writer.writeShort(GarminMessageId.setFileFlag.rawValue)
        writer.writeShort(fileIndex)
        writer.writeByte(flags.rawValue)
        return GFDIEnvelope.build(messageType: GarminMessageId.setFileFlag.rawValue, body: writer.bytes)
    }
}
