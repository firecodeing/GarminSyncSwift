public enum GarminSyncState: Equatable, Sendable {
    case idle
    case requestingFileList
    case fileListReceived(Int)
    case failed(GarminSyncError)
}
