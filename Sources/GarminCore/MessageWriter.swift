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

public struct MessageWriter: Sendable {
    public private(set) var bytes: [UInt8] = []

    public init() {}

    public mutating func writeByte(_ value: UInt8) {
        bytes.append(value)
    }

    public mutating func writeShort(_ value: UInt16) {
        writeByte(UInt8(truncatingIfNeeded: value))
        writeByte(UInt8(truncatingIfNeeded: value >> 8))
    }

    public mutating func writeInt(_ value: UInt32) {
        writeShort(UInt16(truncatingIfNeeded: value))
        writeShort(UInt16(truncatingIfNeeded: value >> 16))
    }

    public mutating func writeLong(_ value: UInt64) {
        writeInt(UInt32(truncatingIfNeeded: value))
        writeInt(UInt32(truncatingIfNeeded: value >> 32))
    }

    public mutating func writeString(_ value: String) throws {
        let utf8 = Array(value.utf8)
        guard utf8.count <= 255 else { throw MessageBufferError.stringTooLong }
        writeByte(UInt8(utf8.count))
        writeBytes(utf8)
    }

    public mutating func writeBytes(_ value: [UInt8]) {
        bytes.append(contentsOf: value)
    }
}
