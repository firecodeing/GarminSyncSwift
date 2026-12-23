import Foundation

public struct ExportedSleepSession: Equatable, Sendable {
    public let inBedStartDate: Date
    public let inBedEndDate: Date
    public let events: [ExportedSleepEvent]

    public init(inBedStartDate: Date, inBedEndDate: Date, events: [ExportedSleepEvent]) {
        self.inBedStartDate = inBedStartDate
        self.inBedEndDate = inBedEndDate
        self.events = events
    }
}
