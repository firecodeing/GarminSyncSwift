import Foundation
import Testing
@testable import Data
@testable import Domain

struct ExportFileNamingTests {
    @Test
    func buildExportPathWithDateAndSuffix() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let year = dateFormatter("yyyy").string(from: date)
        let timestamp = dateFormatter("yyyy-MM-dd_HH-mm-ss").string(from: date)

        let path = ExportFileNaming.buildExportPath(
            ExportDescriptor(
                typeName: "DEVICE_XML",
                date: date,
                suffix: "00000000-0000-0000-0000-000000000001",
                fileExtension: "xml"
            )
        )

        #expect(path == "DEVICE_XML/\(year)/DEVICE_XML_\(timestamp)_00000000-0000-0000-0000-000000000001.xml")
    }

    @Test
    func buildExportPathWithoutDateSkipsYearAndTimestampSegments() {
        let path = ExportFileNaming.buildExportPath(
            ExportDescriptor(
                typeName: "DEVICE_XML",
                date: nil,
                suffix: "abc",
                fileExtension: "bin"
            )
        )

        #expect(path == "DEVICE_XML/DEVICE_XML_abc.bin")
    }

    @Test
    func buildExportPathWithoutSuffixOmitsSuffixSegment() {
        let path = ExportFileNaming.buildExportPath(
            ExportDescriptor(
                typeName: "DEVICE_XML",
                date: nil,
                suffix: "",
                fileExtension: "bin"
            )
        )

        #expect(path == "DEVICE_XML/DEVICE_XML.bin")
    }

    @Test
    func guessFileExtensionDetectsXml() {
        #expect(ExportFileNaming.guessFileExtension([0x3C, 0x3F, 0x78, 0x6D, 0x6C]) == "xml")
        // UTF-8 with BOM
        #expect(
            ExportFileNaming.guessFileExtension([0xEF, 0xBB, 0xBF, 0x3C, 0x3F, 0x78, 0x6D, 0x6C]) == "xml"
        )
    }

    @Test
    func guessFileExtensionDetectsGpx() {
        #expect(ExportFileNaming.guessFileExtension([0x3C, 0x67, 0x70, 0x78]) == "gpx")
    }

    @Test
    func guessFileExtensionDetectsZip() {
        #expect(ExportFileNaming.guessFileExtension([0x50, 0x4B, 0x03, 0x04, 0x00]) == "zip")
    }

    @Test
    func guessFileExtensionDetectsFitMagicAtHeaderOffset() {
        // ".FIT" at offset 8 of the 14-byte FIT header.
        let fit: [UInt8] = [14, 32, 231, 82, 0, 0, 0, 0, 46, 70, 73, 84, 204, 106]
        #expect(ExportFileNaming.guessFileExtension(fit) == "fit")
    }

    @Test
    func guessFileExtensionDetectsJson() {
        #expect(ExportFileNaming.guessFileExtension([0x7B, 0x22, 0x61]) == "json")
        // UTF-8 BOM before the JSON object
        #expect(ExportFileNaming.guessFileExtension([0xEF, 0xBB, 0xBF, 0x7B, 0x22]) == "json")
    }

    @Test
    func guessFileExtensionReturnsNilForUnknownContent() {
        #expect(ExportFileNaming.guessFileExtension([0x00, 0x01, 0x02]) == nil)
        #expect(ExportFileNaming.guessFileExtension([]) == nil)
    }

    private func dateFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        formatter.timeZone = .current
        return formatter
    }
}
