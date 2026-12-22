import Testing
@testable import GarminSyncIos

struct AppTabTests {
    @Test
    func allCasesAreSummaryInsightsAndSettings() {
        #expect(AppTab.allCases == [.summary, .insights, .settings])
    }
}
