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

public enum GFDIEnvelope {
    public static func build(messageType: UInt16, body: [UInt8]) -> [UInt8] {
        var writer = MessageWriter()
        writer.writeShort(0)
        writer.writeShort(messageType)
        writer.writeBytes(body)
        var packet = writer.bytes
        let totalLength = UInt16(truncatingIfNeeded: packet.count + 2)
        packet[0] = UInt8(truncatingIfNeeded: totalLength)
        packet[1] = UInt8(truncatingIfNeeded: totalLength >> 8)
        let crc = ChecksumCalculator.computeCrc(0, packet, packet.startIndex..<packet.endIndex)
        packet.append(UInt8(truncatingIfNeeded: crc))
        packet.append(UInt8(truncatingIfNeeded: crc >> 8))
        return packet
    }

    public static func parse(_ packet: [UInt8]) throws -> (messageType: UInt16, body: [UInt8]) {
        guard packet.count >= 4 else { throw GFDIEnvelopeError.packetTooShort }
        let payloadSize = Int(packet[0]) | (Int(packet[1]) << 8)
        guard payloadSize == packet.count else {
            throw GFDIEnvelopeError.invalidLength(expected: payloadSize, actual: packet.count)
        }
        let expectedCrc = UInt16(packet[payloadSize - 2]) | (UInt16(packet[payloadSize - 1]) << 8)
        let actualCrc = ChecksumCalculator.computeCrc(
            0,
            packet,
            packet.startIndex..<packet.startIndex + payloadSize - 2
        )
        guard expectedCrc == actualCrc else {
            throw GFDIEnvelopeError.crcMismatch(expected: expectedCrc, actual: actualCrc)
        }
        let rawType = UInt16(packet[2]) | (UInt16(packet[3]) << 8)
        let messageType: UInt16 = rawType & 0x8000 != 0 ? (rawType & 0xff) + 5000 : rawType
        let body = Array(packet[4..<(payloadSize - 2)])
        return (messageType, body)
    }
}
