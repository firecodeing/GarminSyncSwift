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

public struct UploadRequestStatusMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let originalMessage: GarminMessageId?
    public let status: GFDIStatus
    public let uploadStatus: UploadStatus?
    public let dataOffset: UInt32
    public let maxFileSize: UInt32
    public let crcSeed: UInt16

    init(
        originalMessage: GarminMessageId?,
        status: GFDIStatus,
        uploadStatus: UploadStatus?,
        dataOffset: UInt32,
        maxFileSize: UInt32,
        crcSeed: UInt16
    ) {
        garminMessage = .response
        self.originalMessage = originalMessage
        self.status = status
        self.uploadStatus = uploadStatus
        self.dataOffset = dataOffset
        self.maxFileSize = maxFileSize
        self.crcSeed = crcSeed
    }

    public var canProceed: Bool {
        status == .ack && uploadStatus == .ok
    }

    static func parseIncoming(
        _ reader: inout MessageReader,
        originalMessage: GarminMessageId?
    ) throws -> UploadRequestStatusMessage {
        let statusCode = try reader.readByte()
        guard let status = GFDIStatus(code: statusCode) else {
            throw GFDIParseError.unknownStatusCode(statusCode)
        }
        guard status == .ack else {
            return UploadRequestStatusMessage(
                originalMessage: originalMessage,
                status: status,
                uploadStatus: nil,
                dataOffset: 0,
                maxFileSize: 0,
                crcSeed: 0
            )
        }
        let uploadStatusCode = try reader.readByte()
        guard let uploadStatus = UploadStatus(rawValue: uploadStatusCode) else {
            throw GFDIParseError.unknownStatusCode(uploadStatusCode)
        }
        let dataOffset = try reader.readInt()
        let maxFileSize = try reader.readInt()
        let crcSeed = try reader.readShort()
        return UploadRequestStatusMessage(
            originalMessage: originalMessage,
            status: status,
            uploadStatus: uploadStatus,
            dataOffset: dataOffset,
            maxFileSize: maxFileSize,
            crcSeed: crcSeed
        )
    }
}
