import Foundation
import Testing
@testable import GarminSyncIos

struct WeeklySuggestionMapperTests {
    @Test
    func labelMatchesSuggestion() {
        #expect(WeeklySuggestionMapper.label(for: .noRestDay) == String(localized: "No rest day"))
        #expect(WeeklySuggestionMapper.label(for: .tooManyTrainingDays) == String(localized: "6+ training days"))
        #expect(WeeklySuggestionMapper.label(for: .longestDayDominant) == String(localized: "One dominant day"))
        #expect(WeeklySuggestionMapper.label(for: .clusteredRestDays) == String(localized: "Rest days clustered"))
    }
}
