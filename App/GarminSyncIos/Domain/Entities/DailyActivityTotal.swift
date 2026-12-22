import Foundation

struct DailyActivityTotal: Equatable, Sendable {
    /// Start of the calendar day the totals belong to.
    let date: Date
    let steps: Int?
    let calories: Double?
    /// Active (move) calories burned during the day.
    let activeCalories: Double?
    /// Moderate-intensity minutes accumulated during the day.
    let moderateMinutes: Int?
    /// Vigorous-intensity minutes accumulated during the day.
    let vigorousMinutes: Int?
    let distance: Double?
    let ascent: Double?

    init(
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
