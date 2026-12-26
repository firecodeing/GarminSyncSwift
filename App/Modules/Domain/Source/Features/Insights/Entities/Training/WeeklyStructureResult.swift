import Foundation

/// Weekly Structure (A5): placement of training and rest days.
public struct WeeklyStructureResult: Equatable, Sendable {
    public let trainingDays: Int
    public let restDays: Int
    public let longestDayWorkload: Double
    public let medianDayWorkload: Double
    public let suggestions: [WeeklySuggestion]
}
