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

/// One supported file type entry of a ``SupportedFileTypesStatusMessage``.
public struct SupportedFileTypeInfo: Equatable, Sendable {
    public let dataType: UInt8
    public let subType: UInt8
    public let typeName: String

    public init(dataType: UInt8, subType: UInt8, typeName: String) {
        self.dataType = dataType
        self.subType = subType
        self.typeName = typeName
    }
}

/// Port of Gadgetbridge's `SupportedFileTypesStatusMessage`: the watch's
/// answer to a ``SupportedFileTypesMessage``. The official client assumes
/// support for the activity and golf types and continues to the next sync
/// step when the status is not an ACK (compatibility fix).
public struct SupportedFileTypesStatusMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let originalMessage: GarminMessageId?
    public let status: GFDIStatus
    public let fileTypes: [SupportedFileTypeInfo]

    init(
        originalMessage: GarminMessageId?,
        status: GFDIStatus,
        fileTypes: [SupportedFileTypeInfo]
    ) {
        garminMessage = .response
        self.originalMessage = originalMessage
        self.status = status
        self.fileTypes = fileTypes
    }

    static func parseIncoming(
        _ reader: inout MessageReader,
        originalMessage: GarminMessageId?
    ) throws -> SupportedFileTypesStatusMessage {
        let statusCode = try reader.readByte()
        guard let status = GFDIStatus(code: statusCode) else {
            throw GFDIParseError.unknownStatusCode(statusCode)
        }
        if status != .ack {
            // See the opengarmin analysis: the official client assumes
            // support for FIT_TYPE_4 and FIT_TYPE_36 and continues to the
            // next step in file synchronization.
            return SupportedFileTypesStatusMessage(
                originalMessage: originalMessage,
                status: status,
                fileTypes: Self.compatibilityFixTypes
            )
        }
        let typeCount = Int(try reader.readByte())
        var fileTypes: [SupportedFileTypeInfo] = []
        for _ in 0..<typeCount {
            let dataType = try reader.readByte()
            let subType = try reader.readByte()
            let typeName = try reader.readString()
            guard GarminFileType.from(dataType: dataType, subType: subType) != nil else {
                // The watch supports a file type we do not support: skip it.
                continue
            }
            fileTypes.append(SupportedFileTypeInfo(dataType: dataType, subType: subType, typeName: typeName))
        }
        return SupportedFileTypesStatusMessage(
            originalMessage: originalMessage,
            status: status,
            fileTypes: fileTypes
        )
    }

    /// The compatibility-fix assumption: activity (FIT_TYPE_4) and golf
    /// (FIT_TYPE_36), matching Android's `SupportedFileTypesStatusMessage`.
    private static var compatibilityFixTypes: [SupportedFileTypeInfo] {
        [
            SupportedFileTypeInfo(dataType: 128, subType: 4, typeName: "FIT_TYPE_4"),
            SupportedFileTypeInfo(dataType: 128, subType: 36, typeName: "FIT_TYPE_36"),
        ]
    }
}
