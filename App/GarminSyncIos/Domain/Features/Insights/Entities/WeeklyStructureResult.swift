import Foundation

/// Weekly Structure (A5): placement of training and rest days.
struct WeeklyStructureResult: Equatable, Sendable {
    let trainingDays: Int
    let restDays: Int
    let longestDayWorkload: Double
    let medianDayWorkload: Double
    let suggestions: [WeeklySuggestion]
}
