enum GarminSyncError: Error, Equatable {
    case connectionFailed(deviceName: String?)
    case encodingFailed
    case fileProcessingFailed(fileName: String)
    /// One or more files could not be synced after all retries; the sync
    /// itself completed and the remaining files were processed.
    case filesFailedToSync(failedFileNames: [String])
}
