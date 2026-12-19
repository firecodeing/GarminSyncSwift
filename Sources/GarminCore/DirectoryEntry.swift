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

import Foundation

public struct DirectoryEntry: Equatable, Sendable {
    public let fileIndex: UInt16
    public let filetype: GarminFileType?
    public let fileNumber: UInt16
    public let specificFlags: UInt8
    public let fileFlags: UInt8
    public let fileSize: UInt32
    public let fileDate: Date?

    public init(
        fileIndex: UInt16,
        filetype: GarminFileType?,
        fileNumber: UInt16,
        specificFlags: UInt8,
        fileFlags: UInt8,
        fileSize: UInt32,
        fileDate: Date?
    ) {
        self.fileIndex = fileIndex
        self.filetype = filetype
        self.fileNumber = fileNumber
        self.specificFlags = specificFlags
        self.fileFlags = fileFlags
        self.fileSize = fileSize
        self.fileDate = fileDate
    }

    public var isAllNull: Bool {
        fileIndex == 0
            && (filetype == nil || filetype == .directory)
            && fileNumber == 0
            && specificFlags == 0
            && fileFlags == 0
            && fileSize == 0
            && fileDate == nil
    }

    static func parse(_ reader: inout MessageReader) throws -> DirectoryEntry {
        let fileIndex = try reader.readShort()
        let dataType = try reader.readByte()
        let subType = try reader.readByte()
        let fileNumber = try reader.readShort()
        let specificFlags = try reader.readByte()
        let fileFlags = try reader.readByte()
        let fileSize = try reader.readInt()
        let fileDate = GarminTimeUtils.garminTimestampToDate(try reader.readInt())
        return DirectoryEntry(
            fileIndex: fileIndex,
            filetype: GarminFileType.from(dataType: dataType, subType: subType),
            fileNumber: fileNumber,
            specificFlags: specificFlags,
            fileFlags: fileFlags,
            fileSize: fileSize,
            fileDate: fileDate
        )
    }
}
