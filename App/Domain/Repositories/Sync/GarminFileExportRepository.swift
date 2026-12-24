import Foundation

// sourcery: AutoMockable
/// File export contract. The write is `async`: the conforming store performs
/// the file I/O on a background executor, never on the Main actor.
public protocol GarminFileExportRepository: Sendable {
    /// Writes the inflated bytes of a non-FIT download to the app's export
    /// directory at the Gadgetbridge `buildExportPath`-equivalent location
    /// (typeName directory, year segment, optional timestamp and UUID
    /// suffix, content-sniffed extension). Existing files are overwritten.
    /// Throws when the write fails.
    func exportDownload(data: [UInt8], descriptor: ExportDescriptor) async throws
}
