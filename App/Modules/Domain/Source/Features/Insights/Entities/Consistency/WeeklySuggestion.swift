import Foundation

/// Suggestion of the weekly-structure insight; the card fires when the
/// suggestion list is non-empty.
public enum WeeklySuggestion: Equatable, Sendable {
    case noRestDay
    case tooManyTrainingDays
    case longestDayDominant
    case clusteredRestDays
}
