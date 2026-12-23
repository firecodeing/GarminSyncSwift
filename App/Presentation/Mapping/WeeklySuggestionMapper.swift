import Domain
import Foundation

/// Maps a weekly-structure suggestion to its display label.
enum WeeklySuggestionMapper {
    static func label(for suggestion: WeeklySuggestion) -> String {
        switch suggestion {
        case .noRestDay:
            return String(localized: "No rest day")
        case .tooManyTrainingDays:
            return String(localized: "6+ training days")
        case .longestDayDominant:
            return String(localized: "One dominant day")
        case .clusteredRestDays:
            return String(localized: "Rest days clustered")
        }
    }
}
