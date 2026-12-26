public enum FileProcessingEvent: Equatable, Sendable {
    case downloaded(fileType: GarminSyncFileType)
    case persistedLocally(fileType: GarminSyncFileType)
    /// Sent once when the download queue has fully drained. Android has no
    /// failed-file summary (B1): per-file failures are log-only and the sync
    /// still completes at drain.
    case allFilesProcessed
}
