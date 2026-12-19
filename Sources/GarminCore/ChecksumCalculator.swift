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

/// CRC-16 used by Garmin GFDI messages and FIT files (polynomial 0x1021).
public enum ChecksumCalculator {
    private static let constants: [UInt16] = [
        0x0000, 0xCC01, 0xD801, 0x1400, 0xF001, 0x3C00, 0x2800, 0xE401,
        0xA001, 0x6C00, 0x7800, 0xB401, 0x5000, 0x9C01, 0x8801, 0x4400,
    ]

    public static func computeCrc(_ data: [UInt8]) -> UInt16 {
        computeCrc(0, data)
    }

    public static func computeCrc(_ initialCrc: UInt16, _ data: [UInt8]) -> UInt16 {
        computeCrc(initialCrc, data, data.startIndex..<data.endIndex)
    }

    public static func computeCrc(_ initialCrc: UInt16, _ data: [UInt8], _ range: Range<Int>) -> UInt16 {
        var crc = initialCrc
        for index in range {
            let byte = data[index]
            crc = (((crc >> 4) & 4095) ^ constants[Int(crc) & 15]) ^ constants[Int(byte) & 15]
            crc = (((crc >> 4) & 4095) ^ constants[Int(crc) & 15]) ^ constants[Int(byte >> 4) & 15]
        }
        return crc
    }
}
