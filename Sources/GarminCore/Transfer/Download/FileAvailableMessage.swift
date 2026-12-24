/*  Copyright (C) 2026 Thomas Kuehne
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

public struct FileAvailableMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let directoryEntry: DirectoryEntry

    init(directoryEntry: DirectoryEntry) {
        garminMessage = .fileAvailable
        self.directoryEntry = directoryEntry
    }

    public var ackBytestream: [UInt8]? {
        GenericStatusMessage.acknowledgement(for: .fileAvailable).packet
    }

    static func parseIncoming(_ reader: inout MessageReader) throws -> FileAvailableMessage {
        FileAvailableMessage(directoryEntry: try DirectoryEntry.parse(&reader))
    }
}
