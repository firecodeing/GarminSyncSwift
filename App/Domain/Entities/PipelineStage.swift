public enum PipelineStage: Equatable, Sendable {
    case idle
    case connecting
    case requestingFiles
    case downloadingFiles(total: Int, current: GarminSyncFileType?, completed: Int)
    case processingLocally(current: GarminSyncFileType, total: Int)
    case exportingToHealthKit(current: GarminSyncFileType, total: Int)
    case completed
    case failed(GarminSyncError)
}
