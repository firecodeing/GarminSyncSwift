/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Testing
@testable import GarminCore

@Suite("GFDI message buffer")
struct MessageBufferTests {
    @Test
    func readsSingleByte() throws {
        var reader = MessageReader([0x78, 0x34, 0x12])
        #expect(try reader.readByte() == 0x78)
        #expect(try reader.readShort() == 0x1234)
    }

    @Test
    func readsLittleEndianPrimitives() throws {
        var reader = MessageReader([0x34, 0x12, 0xEF, 0xCD, 0xAB, 0x89, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08])
        #expect(try reader.readShort() == 0x1234)
        #expect(try reader.readInt() == 0x89ABCDEF)
        #expect(try reader.readLong() == 0x0807060504030201)
        #expect(reader.remaining == 0)
    }

    @Test
    func readsUnitNumberAsUnsigned() throws {
        var reader = MessageReader([0x68, 0x4C, 0x1B, 0xCA])
        #expect(try reader.readInt() == 3390786664)
    }

    @Test
    func readsBytePrefixedString() throws {
        var reader = MessageReader([0x0B, 0x49, 0x6E, 0x73, 0x74, 0x69, 0x6E, 0x63, 0x74, 0x20, 0x32, 0x53])
        #expect(try reader.readString() == "Instinct 2S")
    }

    @Test
    func readsShortPrefixedString() throws {
        var reader = MessageReader([0x02, 0x00, 0x32, 0x53, 0x00, 0x00])
        #expect(try reader.readString2() == "2S")
        #expect(try reader.readString2() == "")
    }

    @Test
    func readBeyondEndThrows() {
        var reader = MessageReader([0x01])
        #expect(throws: MessageBufferError.outOfBounds) { try reader.readShort() }
    }

    @Test
    func readBytesBeyondEndThrows() throws {
        var reader = MessageReader([0x01, 0x02])
        #expect(try reader.readBytes(1) == [0x01])
        #expect(throws: MessageBufferError.outOfBounds) { try reader.readBytes(2) }
    }

    @Test
    func writesLittleEndianPrimitives() throws {
        var writer = MessageWriter()
        writer.writeByte(0x78)
        writer.writeShort(0x1234)
        writer.writeInt(0x89ABCDEF)
        writer.writeLong(0x0807060504030201)
        #expect(writer.bytes == [
            0x78,
            0x34,
            0x12,
            0xEF,
            0xCD,
            0xAB,
            0x89,
            0x01,
            0x02,
            0x03,
            0x04,
            0x05,
            0x06,
            0x07,
            0x08,
        ])
    }

    @Test
    func writesBytePrefixedString() throws {
        var writer = MessageWriter()
        try writer.writeString("Instinct 2S")
        #expect(writer.bytes == [0x0B, 0x49, 0x6E, 0x73, 0x74, 0x69, 0x6E, 0x63, 0x74, 0x20, 0x32, 0x53])
    }

    @Test
    func writeTooLongStringThrows() {
        var writer = MessageWriter()
        #expect(throws: MessageBufferError.stringTooLong) { try writer.writeString(String(repeating: "a", count: 256)) }
        #expect(throws: Never.self) { try writer.writeString(String(repeating: "a", count: 255)) }
    }

    @Test
    func writerReaderRoundTrip() throws {
        var writer = MessageWriter()
        writer.writeShort(5024)
        try writer.writeString("vívoactive 5")
        writer.writeInt(0xDEADBEEF)
        var reader = MessageReader(writer.bytes)
        #expect(try reader.readShort() == 5024)
        #expect(try reader.readString() == "vívoactive 5")
        #expect(try reader.readInt() == 0xDEADBEEF)
    }
}
