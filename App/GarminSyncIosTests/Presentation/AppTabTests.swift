import Testing
@testable import GarminSyncIos

struct AppTabTests {
    @Test
    func allCasesAreSummaryAndSettings() {
        #expect(AppTab.allCases == [.summary, .settings])
    }
}
