enum FileProcessingEvent: Equatable {
    case downloaded(fileName: String)
    case persistedLocally(fileName: String)
    case exportedToHealthKit(fileName: String)
    case failed(fileName: String, error: GarminSyncError)
    /// Sent once when the download queue has fully drained, carrying the
    /// names of the files that failed after all retries. Empty when every
    /// file synced.
    case allFilesProcessed(failedFileNames: [String])
}
