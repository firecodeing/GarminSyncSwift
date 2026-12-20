enum GarminSyncState: Equatable {
    case idle
    case requestingFileList
    case fileListReceived(Int)
    case failed(GarminSyncError)
}
