enum PipelineStage: Equatable, Sendable {
    case idle
    case connecting
    case requestingFiles
    case downloadingFiles(total: Int, current: String?, completed: Int)
    case processingLocally(current: String, total: Int)
    case exportingToHealthKit(current: String, total: Int)
    case completed
    case failed(GarminSyncError)
}
