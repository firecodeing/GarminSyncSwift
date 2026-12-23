public enum GarminSyncError: Error, Equatable, Sendable {
    case connectionFailed(deviceName: String?)
    case encodingFailed
    case fileProcessingFailed(fileType: GarminSyncFileType)
}
