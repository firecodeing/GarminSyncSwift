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

public struct SetFileFlagsStatusMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let originalMessage: GarminMessageId?
    public let status: GFDIStatus
    public let flagsStatus: FlagsStatus
    public let fileIdentifier: UInt16
    public let fileFlags: FileFlags

    init(
        originalMessage: GarminMessageId?,
        status: GFDIStatus,
        flagsStatus: FlagsStatus,
        fileIdentifier: UInt16,
        fileFlags: FileFlags
    ) {
        garminMessage = .response
        self.originalMessage = originalMessage
        self.status = status
        self.flagsStatus = flagsStatus
        self.fileIdentifier = fileIdentifier
        self.fileFlags = fileFlags
    }

    static func parseIncoming(
        _ reader: inout MessageReader,
        originalMessage: GarminMessageId?
    ) throws -> SetFileFlagsStatusMessage {
        let statusCode = try reader.readByte()
        guard let status = GFDIStatus(code: statusCode) else {
            throw GFDIParseError.unknownStatusCode(statusCode)
        }
        guard status == .ack else {
            return SetFileFlagsStatusMessage(
                originalMessage: originalMessage,
                status: status,
                flagsStatus: .error,
                fileIdentifier: 0,
                fileFlags: []
            )
        }
        let flagsStatusCode = try reader.readByte()
        guard let flagsStatus = FlagsStatus(rawValue: flagsStatusCode) else {
            throw GFDIParseError.unknownStatusCode(flagsStatusCode)
        }
        let fileIdentifier = try reader.readShort()
        let flagsCode = try reader.readByte()
        return SetFileFlagsStatusMessage(
            originalMessage: originalMessage,
            status: status,
            flagsStatus: flagsStatus,
            fileIdentifier: fileIdentifier &+ 1,
            fileFlags: FileFlags(rawValue: flagsCode)
        )
    }
}
