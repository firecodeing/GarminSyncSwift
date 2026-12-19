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

public struct CreateFileStatusMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let originalMessage: GarminMessageId?
    public let status: GFDIStatus
    public let createStatus: CreateFileStatus?
    public let fileIndex: UInt16
    public let filetype: GarminFileType?
    public let fileNumber: UInt16

    init(
        originalMessage: GarminMessageId?,
        status: GFDIStatus,
        createStatus: CreateFileStatus?,
        fileIndex: UInt16,
        filetype: GarminFileType?,
        fileNumber: UInt16
    ) {
        garminMessage = .response
        self.originalMessage = originalMessage
        self.status = status
        self.createStatus = createStatus
        self.fileIndex = fileIndex
        self.filetype = filetype
        self.fileNumber = fileNumber
    }

    public var canProceed: Bool {
        status == .ack && createStatus == .ok
    }

    static func parseIncoming(
        _ reader: inout MessageReader,
        originalMessage: GarminMessageId?
    ) throws -> CreateFileStatusMessage {
        let statusCode = try reader.readByte()
        guard let status = GFDIStatus(code: statusCode) else {
            throw GFDIParseError.unknownStatusCode(statusCode)
        }
        guard status == .ack else {
            return CreateFileStatusMessage(
                originalMessage: originalMessage,
                status: status,
                createStatus: nil,
                fileIndex: 0,
                filetype: nil,
                fileNumber: 0
            )
        }
        let createStatusCode = try reader.readByte()
        guard let createStatus = CreateFileStatus(rawValue: createStatusCode) else {
            throw GFDIParseError.unknownStatusCode(createStatusCode)
        }
        let fileIndex = try reader.readShort()
        let dataType = try reader.readByte()
        let subType = try reader.readByte()
        let filetype = GarminFileType.from(dataType: dataType, subType: subType)
        let fileNumber = try reader.readShort()
        return CreateFileStatusMessage(
            originalMessage: originalMessage,
            status: status,
            createStatus: createStatus,
            fileIndex: fileIndex,
            filetype: filetype,
            fileNumber: fileNumber
        )
    }
}
