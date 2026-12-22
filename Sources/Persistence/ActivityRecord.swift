#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class ActivityRecord {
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
    @Relationship
    public var workout: Workout?
    @Relationship
    public var device: Device?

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
        workout: Workout? = nil,
        device: Device? = nil
    ) {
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
        self.workout = workout
        self.device = device
    }
}
#endif
