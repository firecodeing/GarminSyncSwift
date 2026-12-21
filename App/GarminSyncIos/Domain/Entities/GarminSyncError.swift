enum GarminSyncError: Error, Equatable {
    case connectionFailed(deviceName: String?)
    case encodingFailed
    case fileProcessingFailed(fileName: String)
}
