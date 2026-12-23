/*  Tests for garmin_sync_ios.
 The captured-frame vector comes from a Garmin GFDI message; the trailing
 two bytes are the little-endian CRC over the rest of the frame. */

import Testing
@testable import GarminCore

@Suite("GFDI/FIT CRC-16")
struct ChecksumCalculatorTests {
    private func bytes(_ hex: String) -> [UInt8] {
        var data = [UInt8]()
        data.reserveCapacity(hex.count / 2)
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else {
                preconditionFailure("invalid hex byte at offset \(index)")
            }
            data.append(byte)
            index = next
        }
        return data
    }

    @Test
    func computesCapturedFrameCrc() {
        let frame = bytes(
            "2C00A0139600310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253000004B8"
        )
        let expected = UInt16(frame[frame.count - 2]) | (UInt16(frame[frame.count - 1]) << 8)
        #expect(expected == 0xB804)
        #expect(ChecksumCalculator.computeCrc(Array(frame.dropLast(2))) == expected)
    }

    @Test
    func chainsInitialCrc() {
        let frame = bytes(
            "2C00A0139600310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253000004B8"
        )
        let payload = Array(frame.dropLast(2))
        let split = payload.count / 2
        let chained = ChecksumCalculator.computeCrc(
            ChecksumCalculator.computeCrc(Array(payload[..<split])),
            Array(payload[split...])
        )
        #expect(ChecksumCalculator.computeCrc(payload) == chained)
    }

    @Test
    func computesCrcOverRange() {
        let payload: [UInt8] = [0x01, 0x02, 0x03, 0x04, 0xAA, 0xBB, 0x55]
        #expect(ChecksumCalculator.computeCrc(payload)
            == ChecksumCalculator.computeCrc(0, payload, payload.startIndex..<payload.endIndex))
        #expect(ChecksumCalculator.computeCrc(0, [0x01, 0x02, 0x03, 0x04])
            == ChecksumCalculator.computeCrc(0, payload, payload.startIndex..<4))
    }
}
