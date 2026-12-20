import Foundation

struct ExportedSleepSession: Equatable, Sendable {
    let inBedStartDate: Date
    let inBedEndDate: Date
    let events: [ExportedSleepEvent]

    init(inBedStartDate: Date, inBedEndDate: Date, events: [ExportedSleepEvent]) {
        self.inBedStartDate = inBedStartDate
        self.inBedEndDate = inBedEndDate
        self.events = events
    }
}
