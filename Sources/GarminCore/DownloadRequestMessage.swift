/*  Copyright (C) 2024-2026 Daniele Gobbetti, beautiful_orca, Thomas Kuehne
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

public struct DownloadRequestMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let fileIndex: UInt16
    public let dataSize: UInt32
    public let requestType: DownloadRequestType
    public let crcSeed: UInt16
    public let dataOffset: UInt32
    public let requestFlags: UInt8

    init(
        fileIndex: UInt16,
        dataSize: UInt32,
        requestType: DownloadRequestType,
        crcSeed: UInt16 = 0,
        dataOffset: UInt32 = 0,
        requestFlags: UInt8 = 0
    ) {
        garminMessage = .downloadRequest
        self.fileIndex = fileIndex
        self.dataSize = dataSize
        self.requestType = requestType
        self.crcSeed = crcSeed
        self.dataOffset = dataOffset
        self.requestFlags = requestFlags
    }

    public var outgoingMessage: [UInt8]? {
        packet
    }

    public var packet: [UInt8] {
        var writer = MessageWriter()
        writer.writeShort(GarminMessageId.downloadRequest.rawValue)
        writer.writeShort(fileIndex)
        writer.writeInt(dataOffset)
        writer.writeByte(requestType.rawValue)
        writer.writeShort(crcSeed)
        writer.writeInt(dataSize)
        writer.writeByte(requestFlags)
        return GFDIEnvelope.build(messageType: GarminMessageId.downloadRequest.rawValue, body: writer.bytes)
    }
}
