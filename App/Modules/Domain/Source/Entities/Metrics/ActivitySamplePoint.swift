import Foundation

/// One raw activity sample at a resolved timestamp: the per-interval
/// monitoring values a watch recorded. Every value is optional — a
/// sample may carry only some of them, and a sample without a value for
/// a metric produces no point in that metric's series (values are
/// never fabricated). Same-timestamp duplicates are already constructed
/// GB-style by the repository (additive fields summed across the rows
/// sharing a timestamp), so each point here is one timestamp.
public struct ActivitySamplePoint: Equatable, Sendable {
    public let timestamp: Date
    public let steps: Int?
    public let calories: Double?
    /// Active (move) calories burned during the interval.
    public let activeCalories: Int?
    /// Moderate-intensity minutes accumulated during the interval.
    public let moderateMinutes: Int?
    /// Vigorous-intensity minutes accumulated during the interval.
    public let vigorousMinutes: Int?
    public let distance: Double?
    public let ascent: Double?

    public init(
        timestamp: Date,
        steps: Int? = nil,
        calories: Double? = nil,
        activeCalories: Int? = nil,
        moderateMinutes: Int? = nil,
        vigorousMinutes: Int? = nil,
        distance: Double? = nil,
        ascent: Double? = nil
    ) {
        self.timestamp = timestamp
        self.steps = steps
        self.calories = calories
        self.activeCalories = activeCalories
        self.moderateMinutes = moderateMinutes
        self.vigorousMinutes = vigorousMinutes
        self.distance = distance
        self.ascent = ascent
    }
}
