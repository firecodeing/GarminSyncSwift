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

public struct DownloadRequestStatusMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let originalMessage: GarminMessageId?
    public let status: GFDIStatus
    public let downloadStatus: DownloadStatus?
    public let maxFileSize: UInt32

    init(
        originalMessage: GarminMessageId?,
        status: GFDIStatus,
        downloadStatus: DownloadStatus?,
        maxFileSize: UInt32
    ) {
        garminMessage = .response
        self.originalMessage = originalMessage
        self.status = status
        self.downloadStatus = downloadStatus
        self.maxFileSize = maxFileSize
    }

    public var canProceed: Bool {
        status == .ack && downloadStatus == .ok
    }

    static func parseIncoming(
        _ reader: inout MessageReader,
        originalMessage: GarminMessageId?
    ) throws -> DownloadRequestStatusMessage {
        let statusCode = try reader.readByte()
        guard let status = GFDIStatus(code: statusCode) else {
            throw GFDIParseError.unknownStatusCode(statusCode)
        }
        guard status == .ack else {
            return DownloadRequestStatusMessage(
                originalMessage: originalMessage,
                status: status,
                downloadStatus: nil,
                maxFileSize: 0
            )
        }
        let downloadStatusCode = try reader.readByte()
        guard let downloadStatus = DownloadStatus(rawValue: downloadStatusCode) else {
            throw GFDIParseError.unknownStatusCode(downloadStatusCode)
        }
        let maxFileSize = try reader.readInt()
        return DownloadRequestStatusMessage(
            originalMessage: originalMessage,
            status: status,
            downloadStatus: downloadStatus,
            maxFileSize: maxFileSize
        )
    }
}
