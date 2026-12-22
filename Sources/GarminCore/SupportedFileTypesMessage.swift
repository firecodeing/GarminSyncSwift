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

/// Port of Gadgetbridge's `SupportedFileTypesMessage` (garminMessage 5031),
/// an empty-body request for the watch's supported file types. Outgoing
/// only: the watch answers with a ``SupportedFileTypesStatusMessage``.
public struct SupportedFileTypesMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?

    public init() {
        garminMessage = .supportedFileTypesRequest
    }

    public var outgoingMessage: [UInt8]? {
        packet
    }

    public var packet: [UInt8] {
        GFDIEnvelope.build(messageType: GarminMessageId.supportedFileTypesRequest.rawValue, body: [])
    }
}
