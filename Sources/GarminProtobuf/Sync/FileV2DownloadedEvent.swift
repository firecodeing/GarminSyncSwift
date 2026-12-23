/*  Copyright (C) 2025-2026 José Rebelo, Thomas Kuehne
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

public struct FileV2DownloadedEvent: Equatable, Sendable {
    public let item: GDI_Proto_FileAccess_ItemReference?
    public let success: Bool

    public init(item: GDI_Proto_FileAccess_ItemReference?, success: Bool) {
        self.item = item
        self.success = success
    }
}
