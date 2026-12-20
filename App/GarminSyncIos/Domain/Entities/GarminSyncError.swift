enum GarminSyncError: Error, Equatable {
    case connectionFailed(deviceName: String?)
    case encodingFailed
}
