import Foundation

public struct DownloadProgress: Equatable, Sendable {
    public let fileType: GarminSyncFileType
    public let bytesReceived: Int
    public let totalBytes: Int

    public init(fileType: GarminSyncFileType, bytesReceived: Int, totalBytes: Int) {
        self.fileType = fileType
        self.bytesReceived = bytesReceived
        self.totalBytes = totalBytes
    }

    public var fraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, Double(bytesReceived) / Double(totalBytes))
    }
}
