import Foundation

struct DownloadProgress: Equatable, Sendable {
    let fileName: String
    let bytesReceived: Int
    let totalBytes: Int

    var fraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, Double(bytesReceived) / Double(totalBytes))
    }
}
