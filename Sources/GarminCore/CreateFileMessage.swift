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

public struct CreateFileMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let fileSize: UInt32
    public let filetype: GarminFileType?
    public let sendOutgoing: Bool

    init(fileSize: UInt32, filetype: GarminFileType?, sendOutgoing: Bool) {
        garminMessage = .createFile
        self.fileSize = fileSize
        self.filetype = filetype
        self.sendOutgoing = sendOutgoing
    }

    init(fileSize: UInt32, filetype: GarminFileType?) {
        self.init(fileSize: fileSize, filetype: filetype, sendOutgoing: true)
    }

    public var outgoingMessage: [UInt8]? {
        sendOutgoing ? packet : nil
    }

    public var packet: [UInt8] {
        var writer = MessageWriter()
        writer.writeShort(GarminMessageId.createFile.rawValue)
        writer.writeInt(fileSize)
        writer.writeByte(filetype?.dataType ?? 0)
        writer.writeByte(filetype?.subType ?? 0)
        writer.writeShort(0)
        writer.writeByte(0)
        writer.writeByte(0)
        writer.writeShort(0xFFFF)
        writer.writeShort(0)
        writer.writeLong(0)
        return GFDIEnvelope.build(messageType: GarminMessageId.createFile.rawValue, body: writer.bytes)
    }

    static func parseIncoming(_ reader: inout MessageReader) throws -> CreateFileMessage {
        let fileSize = try reader.readInt()
        let dataType = try reader.readByte()
        let subType = try reader.readByte()
        let filetype = GarminFileType.from(dataType: dataType, subType: subType)
        _ = try reader.readShort()
        _ = try reader.readByte()
        _ = try reader.readByte()
        _ = try reader.readShort()
        if reader.remaining >= 2 {
            _ = try reader.readString2()
            if reader.remaining >= 8 {
                _ = try reader.readLong()
            }
        }
        return CreateFileMessage(fileSize: fileSize, filetype: filetype, sendOutgoing: false)
    }
}
