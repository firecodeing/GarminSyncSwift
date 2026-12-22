#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class WorkoutLap {
    public var startTime: Date?
    public var duration: Double?
    public var distance: Double?
    public var averageHeartRate: Int?
    public var maxHeartRate: Int?
    @Relationship
    public var workout: Workout?
    @Relationship
    public var device: Device?

    public init(
        startTime: Date? = nil,
        duration: Double? = nil,
        distance: Double? = nil,
        averageHeartRate: Int? = nil,
        maxHeartRate: Int? = nil,
        workout: Workout? = nil,
        device: Device? = nil
    ) {
        self.startTime = startTime
        self.duration = duration
        self.distance = distance
        self.averageHeartRate = averageHeartRate
        self.maxHeartRate = maxHeartRate
        self.workout = workout
        self.device = device
    }
}
#endif
