import Foundation
import Testing
@testable import Domain

/// Locks the sleep-session duration derivations promoted onto the
/// domain entity: the asleep duration (deep + light + REM, awake
/// excluded) and the in-bed duration (end − start when the session has
/// an end, else the sum of all stage durations).
struct SleepSessionDurationTests {
    private func makeSession(
        startDate: Date = Date(timeIntervalSince1970: 1_772_000_000),
        endDate: Date? = nil,
        deep: TimeInterval = 3_600,
        light: TimeInterval = 7_200,
        rem: TimeInterval = 5_400,
        awake: TimeInterval = 600
    ) -> MyDayStatsSnapshot.SleepSession {
        MyDayStatsSnapshot.SleepSession(
            startDate: startDate,
            endDate: endDate,
            deepDuration: deep,
            lightDuration: light,
            remDuration: rem,
            awakeDuration: awake,
            overallScore: nil
        )
    }

    @Test
    func asleepDurationExcludesAwakeTime() {
        let session = makeSession()
        #expect(session.asleepDuration == 3_600 + 7_200 + 5_400)
    }

    @Test
    func inBedDurationUsesTheEndDateWhenPresent() {
        let start = Date(timeIntervalSince1970: 1_772_000_000)
        let session = makeSession(startDate: start, endDate: start.addingTimeInterval(7 * 3_600 + 60 * 58))
        #expect(session.inBedDuration == 7 * 3_600 + 60 * 58)
    }

    @Test
    func inBedDurationFallsBackToTheStageSumWithoutAnEndDate() {
        let session = makeSession(endDate: nil)
        #expect(session.inBedDuration == 3_600 + 7_200 + 5_400 + 600)
    }
}
