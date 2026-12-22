import Foundation

/// Data implementation of ``GarminFileExportRepository``: writes non-FIT
/// downloads into the app's export directory (`Documents/Garmin`), mirroring
/// Android's writable export directory. User data stays on the device: no
/// network, no secrets.
@MainActor
final class FileExportDirectoryStore: GarminFileExportRepository {
    private let fileManager: FileManager
    private let exportRoot: URL

    init(fileManager: FileManager = .default, exportRoot: URL? = nil) {
        self.fileManager = fileManager
        self.exportRoot = exportRoot ?? Self.defaultExportRoot(fileManager)
    }

    func exportDownload(
        data: [UInt8],
        typeName: String,
        fileDate: Date?,
        uidSuffix: String?,
        fileExtension: String
    ) throws {
        let relativePath = ExportFileNaming.buildExportPath(
            typeName: typeName,
            date: fileDate,
            suffix: uidSuffix ?? "",
            fileExtension: fileExtension
        )
        let outputURL = exportRoot.appendingPathComponent(relativePath)
        // Overwrite an existing file even when it exists: the metadata of
        // non-FIT files is not always available, potentially producing the
        // same name for a newer file (Android behavior).
        try fileManager.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(data).write(to: outputURL)
        if let fileDate {
            try fileManager.setAttributes([.modificationDate: fileDate], ofItemAtPath: outputURL.path)
        }
    }

    private static func defaultExportRoot(_ fileManager: FileManager) -> URL {
        let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
        return documents?.appendingPathComponent("Garmin") ?? URL(fileURLWithPath: NSTemporaryDirectory())
    }
}
