import Foundation
import SQLiteData

@Table("activity_records")
public struct ActivityRecord: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    public var heartRate: Int?
    public var cadence: Int?
    public var distance: Double?
    public var speed: Double?
    public var power: Int?
    public var altitude: Double?
    public var temperature: Int?
    public var latitude: Double?
    public var longitude: Double?
    public var workoutID: Workout.ID?
    public var deviceID: Device.ID?

    public init(
        timestamp: Date,
        heartRate: Int? = nil,
        cadence: Int? = nil,
        distance: Double? = nil,
        speed: Double? = nil,
        power: Int? = nil,
        altitude: Double? = nil,
        temperature: Int? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        workoutID: Workout.ID? = nil,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.timestamp = timestamp
        self.heartRate = heartRate
        self.cadence = cadence
        self.distance = distance
        self.speed = speed
        self.power = power
        self.altitude = altitude
        self.temperature = temperature
        self.latitude = latitude
        self.longitude = longitude
        self.workoutID = workoutID
        self.deviceID = deviceID
    }
}
