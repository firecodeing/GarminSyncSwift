#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class ActivitySample {
    public var timestamp: Date
    public var heartRate: Int?
    public var calories: Double?
    public var activeCalories: Int?
    public var steps: Int?
    public var distance: Double?
    public var activeTime: Double?
    public var cycles: Double?
    public var ascent: Double?
    public var descent: Double?
    public var moderateActivityMinutes: Int?
    public var vigorousActivityMinutes: Int?
    @Relationship
    public var device: Device?

    public init(
        timestamp: Date,
        heartRate: Int? = nil,
        calories: Double? = nil,
        activeCalories: Int? = nil,
        steps: Int? = nil,
        distance: Double? = nil,
        activeTime: Double? = nil,
        cycles: Double? = nil,
        ascent: Double? = nil,
        descent: Double? = nil,
        moderateActivityMinutes: Int? = nil,
        vigorousActivityMinutes: Int? = nil,
        device: Device? = nil
    ) {
        self.timestamp = timestamp
        self.heartRate = heartRate
        self.calories = calories
        self.activeCalories = activeCalories
        self.steps = steps
        self.distance = distance
        self.activeTime = activeTime
        self.cycles = cycles
        self.ascent = ascent
        self.descent = descent
        self.moderateActivityMinutes = moderateActivityMinutes
        self.vigorousActivityMinutes = vigorousActivityMinutes
        self.device = device
    }
}
#endif
