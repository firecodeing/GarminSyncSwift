import Foundation
import SQLiteData

@Table("sleep_sessions")
public struct SleepSession: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var startDate: Date
    public var endDate: Date?
    public var deepDuration: TimeInterval
    public var lightDuration: TimeInterval
    public var remDuration: TimeInterval
    public var awakeDuration: TimeInterval
    public var overallScore: Int?
    public var deviceID: Device.ID?

    public init(
        startDate: Date,
        endDate: Date? = nil,
        deepDuration: TimeInterval = 0,
        lightDuration: TimeInterval = 0,
        remDuration: TimeInterval = 0,
        awakeDuration: TimeInterval = 0,
        overallScore: Int? = nil,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.startDate = startDate
        self.endDate = endDate
        self.deepDuration = deepDuration
        self.lightDuration = lightDuration
        self.remDuration = remDuration
        self.awakeDuration = awakeDuration
        self.overallScore = overallScore
        self.deviceID = deviceID
    }
}
