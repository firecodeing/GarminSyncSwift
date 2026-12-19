/*  Copyright (C) 2024-2026 Daniele Gobbetti, Vadim Radu, Thomas Kuehne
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

public struct FileFlags: OptionSet, Equatable, Sendable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let unk00000001 = FileFlags(rawValue: 1 << 0)
    public static let unk00000010 = FileFlags(rawValue: 1 << 1)
    public static let crypto = FileFlags(rawValue: 1 << 2)
    public static let append = FileFlags(rawValue: 1 << 3)
    public static let archive = FileFlags(rawValue: 1 << 4)
    public static let erase = FileFlags(rawValue: 1 << 5)
    public static let write = FileFlags(rawValue: 1 << 6)
    public static let read = FileFlags(rawValue: 1 << 7)
}
