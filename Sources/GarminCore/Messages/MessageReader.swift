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

public struct MessageReader: Sendable {
    private let bytes: [UInt8]
    private(set) var position: Int

    public init(_ bytes: [UInt8]) {
        self.bytes = bytes
        position = 0
    }

    public var remaining: Int {
        bytes.count - position
    }

    public mutating func readByte() throws -> UInt8 {
        guard position < bytes.count else { throw MessageBufferError.outOfBounds }
        defer { position += 1 }
        return bytes[position]
    }

    public mutating func readShort() throws -> UInt16 {
        let low = UInt16(try readByte())
        let high = UInt16(try readByte())
        return low | (high << 8)
    }

    public mutating func readInt() throws -> UInt32 {
        let low = UInt32(try readShort())
        let high = UInt32(try readShort())
        return low | (high << 16)
    }

    public mutating func readLong() throws -> UInt64 {
        let low = UInt64(try readInt())
        let high = UInt64(try readInt())
        return low | (high << 32)
    }

    public mutating func readString() throws -> String {
        let size = Int(try readByte())
        return String(decoding: try readBytes(size), as: UTF8.self)
    }

    public mutating func readString2() throws -> String {
        let size = Int(try readShort())
        guard size > 0 else { return "" }
        return String(decoding: try readBytes(size), as: UTF8.self)
    }

    public mutating func readBytes(_ count: Int) throws -> [UInt8] {
        guard count >= 0, remaining >= count else { throw MessageBufferError.outOfBounds }
        defer { position += count }
        return Array(bytes[position..<(position + count)])
    }
}
