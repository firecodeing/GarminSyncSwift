import Foundation

// sourcery: AutoMockable
@MainActor
protocol GarminFileExportRepository: AnyObject {
    /// Writes the inflated bytes of a non-FIT download to the app's export
    /// directory at the Gadgetbridge `buildExportPath`-equivalent location
    /// (typeName directory, year segment, optional timestamp and UUID
    /// suffix, content-sniffed extension). Existing files are overwritten.
    /// Throws when the write fails.
    func exportDownload(
        data: [UInt8],
        typeName: String,
        fileDate: Date?,
        uidSuffix: String?,
        fileExtension: String
    ) throws
}
