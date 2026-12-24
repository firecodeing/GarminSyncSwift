/*  Copyright (C) 2023-2024 Petr Kadlec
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

/// XXTEA with little-endian words and a 128-bit key.
///
/// The data length must be a multiple of 4 and at least 8.
public enum Xxtea {
    public enum XxteaError: Error, Equatable {
        case invalidLength(Int)
        case invalidKeyLength(Int)
    }

    private static let delta: UInt32 = 0x9E3779B9

    public static func encrypt(_ data: [UInt8], key: [UInt8]) throws -> [UInt8] {
        var v = try toInts(data)
        let k = try toInts(key)
        let n = v.count
        guard n >= 2 else { throw XxteaError.invalidLength(data.count) }

        var rounds = 6 + 52 / n
        var sum: UInt32 = 0
        var z = v[n - 1]
        while rounds > 0 {
            rounds -= 1
            sum &+= delta
            let e = (sum >> 2) & 3
            for p in 0..<n {
                let y = v[(p + 1) % n]
                v[p] &+= mx(sum, y: y, z: z, p: p, e: e, k: k)
                z = v[p]
            }
        }
        return toBytes(v)
    }

    public static func decrypt(_ data: [UInt8], key: [UInt8]) throws -> [UInt8] {
        var v = try toInts(data)
        let k = try toInts(key)
        let n = v.count
        guard n >= 2 else { throw XxteaError.invalidLength(data.count) }

        let rounds = 6 + 52 / n
        var sum = UInt32(rounds) &* delta
        var y = v[0]
        while sum != 0 {
            let e = (sum >> 2) & 3
            for p in stride(from: n - 1, through: 0, by: -1) {
                let z = v[(p + n - 1) % n]
                v[p] &-= mx(sum, y: y, z: z, p: p, e: e, k: k)
                y = v[p]
            }
            sum &-= delta
        }
        return toBytes(v)
    }

    private static func mx(_ sum: UInt32, y: UInt32, z: UInt32, p: Int, e: UInt32, k: [UInt32]) -> UInt32 {
        let shifted = (z >> 5) ^ (y << 2)
        let rotated = (y >> 3) ^ (z << 4)
        let left = shifted &+ rotated
        let keyIndex = (p & 3) ^ Int(e)
        let right = (sum ^ y) &+ (k[keyIndex] ^ z)
        return left ^ right
    }

    private static func toInts(_ bytes: [UInt8]) throws -> [UInt32] {
        guard bytes.count % 4 == 0, bytes.count >= 8 else {
            throw XxteaError.invalidLength(bytes.count)
        }
        var ints = [UInt32]()
        ints.reserveCapacity(bytes.count / 4)
        var index = bytes.startIndex
        while index < bytes.endIndex {
            var value: UInt32 = 0
            for shift in stride(from: 0, to: 32, by: 8) {
                value |= UInt32(bytes[index]) << shift
                index += 1
            }
            ints.append(value)
        }
        return ints
    }

    private static func toBytes(_ ints: [UInt32]) -> [UInt8] {
        var bytes = [UInt8]()
        bytes.reserveCapacity(ints.count * 4)
        for value in ints {
            for shift in stride(from: 0, to: 32, by: 8) {
                bytes.append(UInt8((value >> shift) & 0xFF))
            }
        }
        return bytes
    }
}
