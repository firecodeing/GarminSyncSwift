public enum FileProcessingEvent: Equatable, Sendable {
    case downloaded(fileType: GarminSyncFileType)
    case persistedLocally(fileType: GarminSyncFileType)
    /// Sent when a file finished processing (persisted locally, exported to
    /// the export directory, or exported to HealthKit): the pipeline counts
    /// it as processed.
    case exportedToHealthKit(fileType: GarminSyncFileType)
    case failed(fileType: GarminSyncFileType, error: GarminSyncError)
    /// Sent once when the download queue has fully drained. Android has no
    /// failed-file summary (B1): per-file failures are log-only and the sync
    /// still completes at drain.
    case allFilesProcessed
}
