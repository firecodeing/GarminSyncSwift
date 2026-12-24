import Domain
import Foundation

/// Data implementation of ``GarminFileExportRepository``: writes non-FIT
/// downloads into the app's export directory (`Documents/Garmin`), mirroring
/// Android's writable export directory. User data stays on the device: no
/// network, no secrets.
///
/// Not Main-actor-isolated: the file write runs behind an `async` API on a
/// background serial queue — no `Data.write` or directory creation on the
/// Main actor. The continuation is resumed exactly once on every path.
///
/// `@unchecked Sendable` with a documented safety invariant: `FileManager`
/// is documented thread-safe, and every access is serialized on
/// `writeQueue`; the remaining stored properties are `Sendable` values.
/// Removal plan: once Foundation marks `FileManager` `Sendable`, the
/// annotation can be dropped.
public final class FileExportDirectoryStore: GarminFileExportRepository, @unchecked Sendable {
    private let fileManager: FileManager
    private let exportRoot: URL
    /// Serial executor for file writes; FIFO keeps each write atomic.
    private let writeQueue = DispatchQueue(label: "com.garminsync.fileexport")

    public init(fileManager: FileManager = .default, exportRoot: URL? = nil) {
        self.fileManager = fileManager
        self.exportRoot = exportRoot ?? Self.defaultExportRoot(fileManager)
    }

    public func exportDownload(data: [UInt8], descriptor: ExportDescriptor) async throws {
        let relativePath = ExportFileNaming.buildExportPath(descriptor)
        let outputURL = exportRoot.appendingPathComponent(relativePath)
        let fileDate = descriptor.date
        // Overwrite an existing file even when it exists: the metadata of
        // non-FIT files is not always available, potentially producing the
        // same name for a newer file (Android behavior).
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            writeQueue.async(execute: DispatchWorkItem {
                do {
                    try self.fileManager.createDirectory(
                        at: outputURL.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )
                    try Data(data).write(to: outputURL)
                    if let fileDate {
                        try self.fileManager.setAttributes(
                            [.modificationDate: fileDate],
                            ofItemAtPath: outputURL.path
                        )
                    }
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            })
        }
    }

    private static func defaultExportRoot(_ fileManager: FileManager) -> URL {
        let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
        return documents?.appendingPathComponent("Garmin") ?? URL(fileURLWithPath: NSTemporaryDirectory())
    }
}
