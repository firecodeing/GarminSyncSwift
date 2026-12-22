import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct FileExportDirectoryStoreTests {
    @Test
    func exportDownloadWritesFileAtNamingPath() throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = FileExportDirectoryStore(exportRoot: root)
        let descriptor = ExportDescriptor(
            typeName: "DEVICE_XML",
            date: nil,
            suffix: "abc",
            fileExtension: "xml"
        )

        try store.exportDownload(data: [1, 2, 3], descriptor: descriptor)

        let relative = ExportFileNaming.buildExportPath(descriptor)
        let output = root.appendingPathComponent(relative)
        #expect(FileManager.default.fileExists(atPath: output.path))
        #expect(try Data(contentsOf: output) == Data([1, 2, 3]))
    }

    @Test
    func exportDownloadOverwritesExistingFile() throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = FileExportDirectoryStore(exportRoot: root)
        let descriptor = ExportDescriptor(
            typeName: "DEVICE_XML",
            date: nil,
            suffix: "abc",
            fileExtension: "xml"
        )

        try store.exportDownload(data: [1], descriptor: descriptor)
        try store.exportDownload(data: [4, 5], descriptor: descriptor)

        // Android overwrites: the metadata of non-FIT files is not always
        // available, potentially producing the same name for a newer file.
        let relative = ExportFileNaming.buildExportPath(descriptor)
        #expect(try Data(contentsOf: root.appendingPathComponent(relative)) == Data([4, 5]))
    }

    @Test
    func exportDownloadWithDateUsesYearSegmentAndSetsModificationDate() throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = FileExportDirectoryStore(exportRoot: root)
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let descriptor = ExportDescriptor(
            typeName: "DEVICE_XML",
            date: date,
            suffix: "",
            fileExtension: "bin"
        )

        try store.exportDownload(data: [7], descriptor: descriptor)

        let relative = ExportFileNaming.buildExportPath(descriptor)
        let output = root.appendingPathComponent(relative)
        #expect(FileManager.default.fileExists(atPath: output.path))
        let attributes = try FileManager.default.attributesOfItem(atPath: output.path)
        #expect(attributes[.modificationDate] as? Date == date)
    }

    private func makeTemporaryRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FileExportDirectoryStoreTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }
}
