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

public struct UploadRequestMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let fileIndex: UInt16
    public let size: UInt32
    public let dataOffset: UInt32
    public let crcSeed: UInt16

    init(fileIndex: UInt16, size: UInt32, dataOffset: UInt32 = 0, crcSeed: UInt16 = 0) {
        garminMessage = .uploadRequest
        self.fileIndex = fileIndex
        self.size = size
        self.dataOffset = dataOffset
        self.crcSeed = crcSeed
    }

    public var outgoingMessage: [UInt8]? {
        packet
    }

    public var packet: [UInt8] {
        var writer = MessageWriter()
        writer.writeShort(GarminMessageId.uploadRequest.rawValue)
        writer.writeShort(fileIndex)
        writer.writeInt(size)
        writer.writeInt(dataOffset)
        writer.writeShort(crcSeed)
        return GFDIEnvelope.build(messageType: GarminMessageId.uploadRequest.rawValue, body: writer.bytes)
    }
}
