import Foundation

public struct DailyActivityTotal: Equatable, Sendable {
    /// Start of the calendar day the totals belong to.
    public let date: Date
    public let steps: Int?
    public let calories: Double?
    /// Active (move) calories burned during the day.
    public let activeCalories: Double?
    /// Moderate-intensity minutes accumulated during the day.
    public let moderateMinutes: Int?
    /// Vigorous-intensity minutes accumulated during the day.
    public let vigorousMinutes: Int?
    public let distance: Double?
    public let ascent: Double?

    public init(
        date: Date,
        steps: Int?,
        calories: Double?,
        activeCalories: Double? = nil,
        moderateMinutes: Int? = nil,
        vigorousMinutes: Int? = nil,
        distance: Double? = nil,
        ascent: Double? = nil
    ) {
        self.date = date
        self.steps = steps
        self.calories = calories
        self.activeCalories = activeCalories
        self.moderateMinutes = moderateMinutes
        self.vigorousMinutes = vigorousMinutes
        self.distance = distance
        self.ascent = ascent
    }
}
