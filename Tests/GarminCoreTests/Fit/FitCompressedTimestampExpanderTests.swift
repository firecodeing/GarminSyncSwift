import Foundation
import Testing
@testable import GarminCore

/// Tests for ``FitCompressedTimestampExpander``: the byte-level rewrite of
/// compressed-timestamp records into normal records, which the fit-swift-sdk
/// can otherwise not decode at all.
@Suite("FIT compressed timestamp expander")
struct FitCompressedTimestampExpanderTests {

    // MARK: - Checksum and structure against real Garmin files

    /// The expander's CRC-16 must be the checksum real Garmin files carry,
    /// and its header layout must match: the file checksum covers the file
    /// header plus the records region.
    @Test
    func crc16MatchesStoredChecksumsOfRealFixtures() throws {
        let fixtures: [(name: String, subdirectory: String)] = [
            ("anonymized_WELLNESS", "Fixtures/monitoring"),
            ("anonymized_METRICS", "Fixtures/metrics"),
            ("anonymized_SLEEP_DATA", "Fixtures/sleep"),
        ]
        for fixture in fixtures {
            let data = try Self.fixtureBytes(name: fixture.name, subdirectory: fixture.subdirectory)
            let headerSize = Int(data[0])
            let dataSize = Int(Self.readUInt32(data, at: 4))
            let stored = UInt16(data[headerSize + dataSize]) | UInt16(data[headerSize + dataSize + 1]) << 8
            let calculated = FitCompressedTimestampExpander.crc16(Array(data[0..<(headerSize + dataSize)]))
            #expect(calculated == stored, "checksum mismatch for \(fixture.name)")
        }
    }

    /// Files without compressed-timestamp records pass through byte for byte.
    @Test
    func expandLeavesFilesWithoutCompressedRecordsUnchanged() throws {
        let data = try Self.fixtureBytes(name: "anonymized_WELLNESS", subdirectory: "Fixtures/monitoring")
        #expect(FitCompressedTimestampExpander.expand(data) == data)
    }

    /// Expansion is idempotent: an expanded file contains no compressed
    /// records, so a second pass changes nothing.
    @Test
    func expansionIsIdempotent() throws {
        let expanded = FitCompressedTimestampExpander.expand(Self.compressedTimestampFile())
        #expect(FitCompressedTimestampExpander.expand(expanded) == expanded)
    }

    // MARK: - Compressed-timestamp records

    /// A monitoring-style file with compressed-timestamp stress records:
    /// the stock SDK aborts it; after expansion every record decodes and
    /// every sample carries its exact, rollover-correct timestamp.
    @Test
    func expandedFileDecodesWithExactTimestamps() throws {
        let original = Self.compressedTimestampFile()

        do {
            try FitMonitoringParser().parse(original)
            Issue.record("the unexpanded file must abort the SDK decoder")
        } catch {
            // expected: unexpectedCompressedTimestampHeaderFound
        }

        let expanded = FitCompressedTimestampExpander.expand(original)
        #expect(expanded != original)

        let parser = FitMonitoringParser()
        try parser.parse(expanded)

        #expect(parser.stresses.map(\.value) == [30, 40, 50])
        // The reference is seeded by the monitoring record (low 5 bits 28):
        // offset 30 stays in the same 32-second window, offset 2 rolls over.
        let expectedTimestamps: [UInt32] = [0x6000_001C, 0x6000_001E, 0x6000_0022]
        for (sample, expected) in zip(parser.stresses, expectedTimestamps) {
            let date = try #require(sample.timestamp)
            #expect(GarminTimeUtils.dateToGarminTimestamp(date) == expected)
        }
    }

    /// The type detector reads the file_id message of a compressed file
    /// instead of rejecting it as unreadable.
    @Test
    func detectorReadsCompressedFile() {
        let original = Self.compressedTimestampFile()
        #expect(FitFileTypeDetector.analyze(original) == .detected(.monitor))
    }

    // MARK: - Fixture builder

    /// A minimal but structurally valid FIT file whose stress records use
    /// compressed-timestamp headers: a file_id record declaring the
    /// monitor type, a monitoring record seeding the reference timestamp,
    /// a normal stress record, and two compressed stress records — the
    /// second exercising the 32-second rollover.
    private static func compressedTimestampFile() -> [UInt8] {
        var records = [UInt8]()

        // file_id (local 2): type = 32 (monitor), field 0, uint8.
        records.append(contentsOf: [0x42, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00])
        records.append(contentsOf: [0x02, 32])

        // monitoring (local 1, global 55): timestamp 253 (uint32) and a
        // one-byte field. The record seeds the reference at 0x6000001C.
        records.append(contentsOf: [0x41, 0x00, 0x00, 55, 0x00, 0x02, 253, 0x04, 0x86, 0x00, 0x01, 0x02])
        records.append(contentsOf: [0x01, 0x1C, 0x00, 0x00, 0x60, 0x02])

        // stress_level (local 0, global 227): stress value, field 0, sint16.
        records.append(contentsOf: [0x40, 0x00, 0x00, 227, 0x00, 0x01, 0x00, 0x02, 0x83])
        records.append(contentsOf: [0x00, 0x1E, 0x00]) // normal record, stress 30
        records.append(contentsOf: [0x80 | 30, 0x28, 0x00]) // compressed, offset 30, stress 40
        records.append(contentsOf: [0x80 | 2, 0x32, 0x00]) // compressed, offset 2, stress 50

        var file = [UInt8]([
            14, 16, 0x54, 0x1D, // 14-byte header, protocol 16, profile version
            0x00, 0x00, 0x00, 0x00, // data size placeholder
            0x2E, 0x46, 0x49, 0x54, // ".FIT"
        ])
        writeUInt32(&file, at: 4, value: UInt32(records.count))
        appendUInt16(&file, FitCompressedTimestampExpander.crc16(Array(file[0..<12])))
        file.append(contentsOf: records)
        appendUInt16(&file, FitCompressedTimestampExpander.crc16(file))
        return file
    }

    private static func fixtureBytes(name: String, subdirectory: String) throws -> [UInt8] {
        guard let url = Bundle.module.url(
            forResource: name,
            withExtension: "fit",
            subdirectory: subdirectory
        ) else {
            throw FileNotFoundError(name: name)
        }
        return [UInt8](try Data(contentsOf: url))
    }

    private struct FileNotFoundError: Error {
        let name: String
    }

    private static func readUInt32(_ data: [UInt8], at offset: Int) -> UInt32 {
        UInt32(data[offset])
            | UInt32(data[offset + 1]) << 8
            | UInt32(data[offset + 2]) << 16
            | UInt32(data[offset + 3]) << 24
    }

    private static func writeUInt32(_ data: inout [UInt8], at offset: Int, value: UInt32) {
        data[offset] = UInt8(value & 0xFF)
        data[offset + 1] = UInt8((value >> 8) & 0xFF)
        data[offset + 2] = UInt8((value >> 16) & 0xFF)
        data[offset + 3] = UInt8((value >> 24) & 0xFF)
    }

    private static func appendUInt16(_ data: inout [UInt8], _ value: UInt16) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
    }
}
