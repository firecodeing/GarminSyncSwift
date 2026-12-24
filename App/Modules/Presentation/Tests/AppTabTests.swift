import Testing
@testable import Presentation

struct AppTabTests {
    @Test
    func allCasesAreSummaryInsightsAndSettings() {
        #expect(AppTab.allCases == [.summary, .insights, .settings])
    }
}
