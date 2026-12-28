import Foundation
import Testing
@testable import Domain

/// Locks the sleep-night insight computation promoted onto the domain:
/// the deep-early / REM-late night pattern (plan section 6) over the
/// night's stage events.
struct SleepNightInsightComputerTests {
    private let nightStart = Date(timeIntervalSince1970: 1_772_000_000)

    private func event(_ hourOffset: Int, _ durationMinutes: Int, _ stage: String) -> MyDayStatsSnapshot
        .SleepStageEvent
    {
        let start = nightStart.addingTimeInterval(TimeInterval(hourOffset * 3_600))
        return MyDayStatsSnapshot.SleepStageEvent(
            startDate: start,
            endDate: start.addingTimeInterval(TimeInterval(durationMinutes * 60)),
            stage: stage
        )
    }

    @Test
    func deepEarlyAndRemLateHoldsThePattern() {
        // A 10-hour night: deep in the first half, REM in the second.
        let events = [
            event(0, 240, "deep"), // 00:00–04:00 deep (first half)
            event(4, 120, "light"),
            event(6, 120, "rem"), // 06:00–08:00 REM (second half)
            event(8, 120, "light"),
        ]
        #expect(SleepNightInsightComputer.hasDeepEarlyRemLatePattern(events: events))
    }

    @Test
    func remInTheFirstHalfDoesNotHoldThePattern() {
        let events = [
            event(0, 120, "rem"), // REM early
            event(2, 240, "deep"),
            event(6, 120, "rem"),
        ]
        #expect(!SleepNightInsightComputer.hasDeepEarlyRemLatePattern(events: events))
    }

    @Test
    func deepInTheSecondHalfDoesNotHoldThePattern() {
        let events = [
            event(0, 120, "light"),
            event(6, 240, "deep"), // deep late
            event(2, 120, "rem"),
        ]
        #expect(!SleepNightInsightComputer.hasDeepEarlyRemLatePattern(events: events))
    }

    @Test
    func unknownStageStringsAreSkipped() {
        let events = [
            event(0, 240, "deep"),
            event(4, 60, "unknown-stage"),
            event(6, 120, "rem"),
        ]
        #expect(SleepNightInsightComputer.hasDeepEarlyRemLatePattern(events: events))
    }

    @Test
    func anEmptyNightDoesNotHoldThePattern() {
        #expect(!SleepNightInsightComputer.hasDeepEarlyRemLatePattern(events: []))
    }
}
