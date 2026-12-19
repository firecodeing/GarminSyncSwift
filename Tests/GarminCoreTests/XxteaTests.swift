/*  Tests for garmin_sync_ios.
 The cross-language vector was generated with an independent Python
 implementation of the same little-endian XXTEA variant. */

import Testing
@testable import GarminCore

@Suite("XXTEA")
struct XxteaTests {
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
    func matchesCrossLanguageVector() throws {
        let key = [UInt8](0...15)
        let plaintext = bytes("0102030405060708090A0B0C0D0E0F1011121314")
        let ciphertext = try Xxtea.encrypt(plaintext, key: key)
        #expect(ciphertext == bytes("7C91292CBEE96202AC4B609FDD6582B193A1C45B"))
        #expect(try Xxtea.decrypt(ciphertext, key: key) == plaintext)
    }

    @Test(arguments: [2, 3, 4, 8, 13, 16, 64])
    func roundTripsVariousSizes(wordCount: Int) throws {
        let key = [UInt8](repeating: 0xA5, count: 16)
        let plaintext = (0..<(wordCount * 4)).map { UInt8(truncatingIfNeeded: $0) }
        let ciphertext = try Xxtea.encrypt(plaintext, key: key)
        #expect(ciphertext.count == plaintext.count)
        #expect(try Xxtea.decrypt(ciphertext, key: key) == plaintext)
    }

    @Test
    func rejectsInvalidDataLengths() {
        let key = [UInt8](repeating: 0, count: 16)
        #expect(throws: Xxtea.XxteaError.invalidLength(3)) {
            try Xxtea.encrypt([0x01, 0x02, 0x03], key: key)
        }
        #expect(throws: Xxtea.XxteaError.self) {
            try Xxtea.encrypt([0x01, 0x02], key: key)
        }
        #expect(throws: Xxtea.XxteaError.self) {
            try Xxtea.encrypt([UInt8](repeating: 0, count: 8), key: [0x01, 0x02])
        }
    }
}
