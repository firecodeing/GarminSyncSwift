import Foundation
import Testing
@testable import Domain
@testable import Presentation

/// Locks the week sleep bars' data mapping against the HTML `#week-sleep`
/// geometry: the per-night totals and the dashed average rule are in
/// minutes on the same scale as the bars (the average is never divided a
/// second time, which rendered the rule near the plot floor), and the
/// y domain is the fixed 9-hour design constant, never auto-fit.
///
/// Main-actor isolated: the helpers under test are static members of the
/// `StackedStageBars` view, so calling them off the Main actor traps at
/// runtime.
@MainActor
struct StackedStageBarsTests {
    private func makeSession(
        deep: Double,
        light: Double,
        rem: Double,
        awake: Double
    ) -> MyDayStatsSnapshot.SleepSession {
        MyDayStatsSnapshot.SleepSession(
            startDate: Date(),
            endDate: nil,
            deepDuration: deep,
            lightDuration: light,
            remDuration: rem,
            awakeDuration: awake,
            overallScore: nil
        )
    }

    @Test
    func totalMinutesSumsTheSleptStages() {
        // 1 h deep + 2 h light + 1.5 h REM = 4.5 h = 270 minutes.
        let session = makeSession(deep: 3_600, light: 7_200, rem: 5_400, awake: 600)
        #expect(StackedStageBars.totalMinutes(of: session) == 270)
    }

    @Test
    func averageRuleHeightIsInMinutesNotHours() {
        // The average of two 270-minute nights is 270 minutes. The old
        // double division returned 4.5 and drew the rule at the bottom
        // of the fixed 540-minute domain.
        let sessions = [
            makeSession(deep: 3_600, light: 7_200, rem: 5_400, awake: 600),
            makeSession(deep: 3_600, light: 7_200, rem: 5_400, awake: 600),
        ]
        #expect(StackedStageBars.averageTotalMinutes(ofSessions: sessions) == 270)
    }

    @Test
    func averageOfUnevenNightsIsTheMeanOfTheirTotals() {
        let sessions = [
            makeSession(deep: 3_600, light: 7_200, rem: 5_400, awake: 600), // 270 min
            makeSession(deep: 1_800, light: 3_600, rem: 2_700, awake: 300), // 135 min
        ]
        #expect(StackedStageBars.averageTotalMinutes(ofSessions: sessions) == 202.5)
    }

    @Test
    func averageWithoutSessionsIsZero() {
        #expect(StackedStageBars.averageTotalMinutes(ofSessions: []) == 0)
    }

    @Test
    func yDomainIsTheFixedNineHourDesignConstant() {
        // The HTML `#week-sleep` mounts `yMax = 9` hours — a fixed
        // 540-minute domain, never auto-fit to the plotted nights.
        #expect(StackedStageBars.yDomain == 0...540)
    }
}
