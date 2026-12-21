import Foundation

struct ExportedSleepEvent: Equatable, Sendable {
    let startDate: Date
    let endDate: Date
    let stage: ExportedSleepStage

    init(startDate: Date, endDate: Date, stage: ExportedSleepStage) {
        self.startDate = startDate
        self.endDate = endDate
        self.stage = stage
    }
}
