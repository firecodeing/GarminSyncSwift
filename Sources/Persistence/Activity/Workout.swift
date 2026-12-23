import Foundation
import SQLiteData

@Table("workouts")
public struct Workout: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var title: String
    public var sport: String?
    public var startDate: Date
    public var endDate: Date?
    public var distance: Double?
    public var duration: TimeInterval?
    public var averageHeartRate: Int?
    public var maxHeartRate: Int?
    public var calories: Int?
    public var deviceID: Device.ID?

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
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.title = title
        self.startDate = startDate
        self.sport = sport
        self.endDate = endDate
        self.distance = distance
        self.duration = duration
        self.averageHeartRate = averageHeartRate
        self.maxHeartRate = maxHeartRate
        self.calories = calories
        self.deviceID = deviceID
    }
}
