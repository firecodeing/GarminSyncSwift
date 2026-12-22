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

/// Port of Gadgetbridge's `FilterStatusMessage`: the watch's answer to a
/// ``FilterMessage``. The official client continues to the next sync step
/// regardless of the status, so a non-ACK status applies a compatibility
/// fix instead of aborting the sequence.
public struct FilterStatusMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let originalMessage: GarminMessageId?
    public let status: GFDIStatus
    public let unk: UInt8

    init(originalMessage: GarminMessageId?, status: GFDIStatus, unk: UInt8) {
        garminMessage = .response
        self.originalMessage = originalMessage
        self.status = status
        self.unk = unk
    }

    static func parseIncoming(
        _ reader: inout MessageReader,
        originalMessage: GarminMessageId?
    ) throws -> FilterStatusMessage {
        let statusCode = try reader.readByte()
        guard let status = GFDIStatus(code: statusCode) else {
            throw GFDIParseError.unknownStatusCode(statusCode)
        }
        // See the opengarmin analysis: the official client continues to the
        // next step in file synchronization regardless of the status. On a
        // non-ACK status the trailing byte is not consumed and the
        // compatibility fix reports unk = 1.
        if status == .ack, reader.remaining > 0 {
            return FilterStatusMessage(
                originalMessage: originalMessage,
                status: status,
                unk: try reader.readByte()
            )
        }
        return FilterStatusMessage(originalMessage: originalMessage, status: status, unk: 1)
    }
}
