import Foundation
import SQLiteData

@Table("sleep_stage_events")
public struct SleepStageEvent: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var startDate: Date
    public var endDate: Date
    /// Raw sleep stage value: "awake", "light", "rem" or "deep".
    public var stage: String
    public var deviceID: Device.ID?

    public init(startDate: Date, endDate: Date, stage: String, deviceID: Device.ID? = nil) {
        id = UUID()
        self.startDate = startDate
        self.endDate = endDate
        self.stage = stage
        self.deviceID = deviceID
    }
}
