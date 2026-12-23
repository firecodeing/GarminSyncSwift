import Foundation

public struct ExportedSleepEvent: Equatable, Sendable {
    public let startDate: Date
    public let endDate: Date
    public let stage: ExportedSleepStage

    public init(startDate: Date, endDate: Date, stage: ExportedSleepStage) {
        self.startDate = startDate
        self.endDate = endDate
        self.stage = stage
    }
}
