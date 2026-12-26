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

import FITSwiftSDK
import Foundation

/// Content-based FIT file-type detection, used by the device-storage import
/// flow. Reads the FIT `file_id` message from the bytes and maps its `type`
/// field to a ``GarminFileType``; the raw value matches the FIT profile
/// file-type numbering that ``GarminFileType/subType`` already encodes, so
/// the mapping is `GarminFileType.from(dataType: 128, subType:)` (128 is the
/// FIT-file `dataType` per ``GarminFileType/dataType``).
public enum FitFileTypeDetector {
    /// The outcome of analyzing FIT file bytes.
    public enum Detection: Equatable, Sendable {
        /// The `file_id` message declared a known FIT file type.
        case detected(GarminFileType)
        /// The bytes are a readable FIT file whose `file_id` type is missing
        /// or unknown: the caller should offer a manual type selection.
        case undetectableType
        /// The bytes are not a readable FIT file.
        case notFitFile
    }

    /// Reads the FIT `file_id` message from `data` and maps its `type`
    /// field to a ``GarminFileType``. Returns nil when the data is not a
    /// readable FIT file, has no `file_id` message, or the type value is
    /// not a known FIT file type.
    public static func detect(_ data: [UInt8]) -> GarminFileType? {
        switch analyze(data) {
        case .detected(let fileType):
            return fileType
        case .undetectableType, .notFitFile:
            return nil
        }
    }

    /// Analyzes `data` like ``detect(_:)`` but also reports whether the
    /// bytes are a readable FIT file at all, so callers can distinguish a
    /// non-FIT file (error) from a FIT file with an unknown type (manual
    /// type selection).
    public static func analyze(_ data: [UInt8]) -> Detection {
        // Compressed-timestamp records abort the SDK decoder, so such a file
        // would read as "not a FIT file" even though its file_id decodes.
        let data = FitCompressedTimestampExpander.expand(data)
        let decoder = Decoder(stream: InputStream(data: Data(data)))
        let broadcaster = MesgBroadcaster()
        let listener = FileIdTypeListener()
        decoder.addMesgListener(broadcaster)
        broadcaster.addListener(listener)
        do {
            try decoder.read()
        } catch {
            return .notFitFile
        }
        guard
            let rawValue = listener.fileTypeRawValue,
            let fileType = GarminFileType.from(dataType: 128, subType: rawValue) else
        {
            return .undetectableType
        }
        return .detected(fileType)
    }
}

/// Captures the raw `type` field value of the `file_id` message. The raw
/// value is read instead of `FileIdMesg.getType()` because the SDK enum
/// collapses unknown raw values to `.invalid`, which would lose the
/// distinction between a known and an unknown FIT file type.
private final class FileIdTypeListener: FileIdMesgListener {
    var fileTypeRawValue: UInt8?

    func onMesg(_ mesg: FileIdMesg) throws {
        fileTypeRawValue = mesg.getFieldValue(fieldNum: FileIdMesg.typeFieldNum, index: 0) as? UInt8
    }
}
