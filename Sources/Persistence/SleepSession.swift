#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class SleepSession {
    public var startDate: Date
    public var endDate: Date?
    public var deepDuration: TimeInterval
    public var lightDuration: TimeInterval
    public var remDuration: TimeInterval
    public var awakeDuration: TimeInterval
    public var overallScore: Int?
    @Relationship
    public var device: Device?

    public init(
        startDate: Date,
        endDate: Date? = nil,
        deepDuration: TimeInterval = 0,
        lightDuration: TimeInterval = 0,
        remDuration: TimeInterval = 0,
        awakeDuration: TimeInterval = 0,
        overallScore: Int? = nil,
        device: Device? = nil
    ) {
        self.startDate = startDate
        self.endDate = endDate
        self.deepDuration = deepDuration
        self.lightDuration = lightDuration
        self.remDuration = remDuration
        self.awakeDuration = awakeDuration
        self.overallScore = overallScore
        self.device = device
    }
}
#endif
