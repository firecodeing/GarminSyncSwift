import Foundation
import SQLiteData

@Table("sleep_stage_events")
public struct SleepStageEvent: Equatable, Identifiable, Sendable {
    /// Sleep stage of the event, mirroring GarminCore `SleepStage`. The
    /// column stays TEXT; the raw values are the stage names.
    public enum Stage: String, Sendable {
        case awake
        case light
        case deep
        case rem
    }

    public let id: UUID
    public var startDate: Date
    public var endDate: Date
    public var stage: Stage
    public var deviceID: Device.ID?

    public init(startDate: Date, endDate: Date, stage: Stage, deviceID: Device.ID? = nil) {
        id = UUID()
        self.startDate = startDate
        self.endDate = endDate
        self.stage = stage
        self.deviceID = deviceID
    }
}

extension SleepStageEvent.Stage: QueryBindable {}
