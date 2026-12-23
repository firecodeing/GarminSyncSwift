import Foundation
import SQLiteData

@Table("workout_laps")
public struct WorkoutLap: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var startTime: Date?
    public var duration: Double?
    public var distance: Double?
    public var averageHeartRate: Int?
    public var maxHeartRate: Int?
    public var workoutID: Workout.ID?
    public var deviceID: Device.ID?

    public init(
        startTime: Date? = nil,
        duration: Double? = nil,
        distance: Double? = nil,
        averageHeartRate: Int? = nil,
        maxHeartRate: Int? = nil,
        workoutID: Workout.ID? = nil,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.startTime = startTime
        self.duration = duration
        self.distance = distance
        self.averageHeartRate = averageHeartRate
        self.maxHeartRate = maxHeartRate
        self.workoutID = workoutID
        self.deviceID = deviceID
    }
}
