#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class Workout {
    public var title: String
    public var sport: String?
    public var startDate: Date
    public var endDate: Date?
    public var distance: Double?
    public var duration: TimeInterval?
    public var averageHeartRate: Int?
    public var maxHeartRate: Int?
    public var calories: Int?
    @Relationship
    public var device: Device?

    public init(
        title: String,
        startDate: Date,
        sport: String? = nil,
        endDate: Date? = nil,
        distance: Double? = nil,
        duration: TimeInterval? = nil,
        averageHeartRate: Int? = nil,
        maxHeartRate: Int? = nil,
        calories: Int? = nil,
        device: Device? = nil
    ) {
        self.title = title
        self.startDate = startDate
        self.sport = sport
        self.endDate = endDate
        self.distance = distance
        self.duration = duration
        self.averageHeartRate = averageHeartRate
        self.maxHeartRate = maxHeartRate
        self.calories = calories
        self.device = device
    }
}
#endif
