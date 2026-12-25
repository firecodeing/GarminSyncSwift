import Foundation
import SQLiteData

/// The time spent in each of the five heart-rate zones during a workout,
/// parsed from the activity file's time-in-zone message.
@Table("workout_time_in_zones")
public struct WorkoutTimeInZone: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date?
    public var zone1: Double?
    public var zone2: Double?
    public var zone3: Double?
    public var zone4: Double?
    public var zone5: Double?
    public var workoutID: Workout.ID?
    public var deviceID: Device.ID?

    public init(
        timestamp: Date? = nil,
        zone1: Double? = nil,
        zone2: Double? = nil,
        zone3: Double? = nil,
        zone4: Double? = nil,
        zone5: Double? = nil,
        workoutID: Workout.ID? = nil,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.timestamp = timestamp
        self.zone1 = zone1
        self.zone2 = zone2
        self.zone3 = zone3
        self.zone4 = zone4
        self.zone5 = zone5
        self.workoutID = workoutID
        self.deviceID = deviceID
    }
}
