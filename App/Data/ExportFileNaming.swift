import Domain
import Foundation

/// Ports of Gadgetbridge's `GarminUtils.buildExportPath` and
/// `FileUtils.guessFileExtension`, used for the non-FIT export directory
/// (A5). Pure functions so the naming and content sniffing stay testable.
public enum ExportFileNaming {
    /// `[TYPE]/[yyyy]/[TYPE]_[yyyy-MM-dd_HH-mm-ss]_[suffix].[extension]`.
    /// The year subdirectory and the timestamp body are skipped when `date`
    /// is nil, yielding `[TYPE]/[TYPE]_[suffix].[extension]`.
    public static func buildExportPath(_ descriptor: ExportDescriptor) -> String {
        let typeName = descriptor.typeName
        let date = descriptor.date
        let suffix = descriptor.suffix
        let fileExtension = descriptor.fileExtension
        var path = typeName + "/"
        if let date {
            path += "\(yearFormatter.string(from: date))/"
        }
        path += typeName
        if let date {
            path += "_" + timestampFormatter.string(from: date)
        }
        if !suffix.isEmpty {
            path += "_" + suffix
        }
        path += "." + fileExtension
        return path
    }

    /// Content sniffing per `FileUtils.guessFileExtension`: XML/GPX/ZIP/FIT
    /// magic headers and JSON, else nil (the caller falls back to "bin").
    public static func guessFileExtension(_ data: [UInt8]) -> String? {
        for header in xmlHeaders where data.starts(with: header) {
            return "xml"
        }
        for header in gpxHeaders where data.starts(with: header) {
            return "gpx"
        }
        if data.starts(with: [0x50, 0x4B, 0x03, 0x04]) {
            return "zip"
        }
        // FIT magic ".FIT" at offset 8 of the 14-byte header.
        if data.count > 13, data[8] == 0x2E, data[9] == 0x46, data[10] == 0x49, data[11] == 0x54 {
            return "fit"
        }
        if data.starts(with: [0x7B, 0x22]) {
            // plain JSON
            return "json"
        }
        if data.starts(with: [0xEF, 0xBB, 0xBF, 0x7B, 0x22]) {
            // JSON with a leading UTF-8 byte order mark
            return "json"
        }
        return nil
    }

    private static var xmlHeaders: [[UInt8]] {
        [
            [0x3C, 0x3F, 0x78, 0x6D, 0x6C], // <?xml
            [0xEF, 0xBB, 0xBF, 0x3C, 0x3F, 0x78, 0x6D, 0x6C], // UTF-8 with BOM
            [0x3C, 0x00, 0x3F, 0x00, 0x78, 0x00, 0x6D, 0x00, 0x6C, 0x00], // UTF-16 LE
            [0xFF, 0xFE, 0x3C, 0x00, 0x3F, 0x00, 0x78, 0x00, 0x6D, 0x00, 0x6C, 0x00], // UTF-16 LE with BOM
            [0x00, 0x3C, 0x00, 0x3F, 0x00, 0x78, 0x00, 0x6D, 0x00, 0x6C], // UTF-16 BE
            [0xFE, 0xFF, 0x00, 0x3C, 0x00, 0x3F, 0x00, 0x78, 0x00, 0x6D, 0x00, 0x6C], // UTF-16 BE with BOM
        ]
    }

    private static var gpxHeaders: [[UInt8]] {
        [
            [0x3C, 0x67, 0x70, 0x78], // <gpx
            [0xEF, 0xBB, 0xBF, 0x3C, 0x67, 0x70, 0x78], // UTF-8 with BOM
            [0x3C, 0x00, 0x67, 0x00, 0x70, 0x00, 0x78, 0x00], // UTF-16 LE
            [0xFF, 0xFE, 0x3C, 0x00, 0x67, 0x00, 0x70, 0x00, 0x78, 0x00], // UTF-16 LE with BOM
            [0x00, 0x3C, 0x00, 0x67, 0x00, 0x70, 0x00, 0x78], // UTF-16 BE
            [0xFE, 0xFF, 0x00, 0x3C, 0x00, 0x67, 0x00, 0x70, 0x00, 0x78], // UTF-16 BE with BOM
        ]
    }

    // Formatters are built per call: a shared DateFormatter would not be
    // concurrency-safe under Swift 6 strict checking.
    private static var yearFormatter: DateFormatter {
        makeFormatter(dateFormat: "yyyy")
    }

    private static var timestampFormatter: DateFormatter {
        makeFormatter(dateFormat: "yyyy-MM-dd_HH-mm-ss")
    }

    private static func makeFormatter(dateFormat: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = dateFormat
        formatter.timeZone = .current
        return formatter
    }
}
