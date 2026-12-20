enum FileProcessingEvent: Equatable {
    case downloaded(fileName: String)
    case persistedLocally(fileName: String)
    case exportedToHealthKit(fileName: String)
    case failed(fileName: String, error: GarminSyncError)
}
