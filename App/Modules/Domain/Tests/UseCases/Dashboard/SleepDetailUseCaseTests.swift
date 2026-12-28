import Foundation
import Testing
@testable import Domain

/// Locks the sleep detail use case rules promoted out of the view
/// model: the night selection at a day's midnight and the S4 regularity
/// computation routed through the use case.
struct SleepDetailUseCaseTests {
    private let calendar = Calendar.current
    private let today = Calendar.current.startOfDay(for: Date())

    private func makeUseCase() -> SleepDetailUseCase {
        SleepDetailUseCase(repository: MyDayStatsRepositoryMock())
    }

    private func makeSession(
        startDate: Date,
        endDate: Date?,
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

    // MARK: Night selection

    @Test
    func selectNightPicksTheSessionSpanningTheDaysMidnight() {
        let useCase = makeUseCase()
        let nightStart = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let night = makeSession(startDate: nightStart, endDate: today.addingTimeInterval(6 * 3_600))
        let otherNight = makeSession(
            startDate: calendar.date(byAdding: .day, value: -4, to: today) ?? today,
            endDate: calendar.date(byAdding: .day, value: -3, to: today) ?? today
        )
        let selected = useCase.selectNight(at: today, in: [otherNight, night])
        #expect(selected == night)
    }

    @Test
    func selectNightPrefersTheLatestStartingSpanningSession() {
        let useCase = makeUseCase()
        let earlier = makeSession(
            startDate: calendar.date(byAdding: .day, value: -1, to: today) ?? today,
            endDate: today.addingTimeInterval(6 * 3_600)
        )
        let later = makeSession(
            startDate: calendar.date(byAdding: .hour, value: -20, to: today) ?? today,
            endDate: today.addingTimeInterval(4 * 3_600)
        )
        let selected = useCase.selectNight(at: today, in: [earlier, later])
        #expect(selected == later)
    }

    @Test
    func selectNightIsNilWhenNoSessionSpansTheMidnight() {
        let useCase = makeUseCase()
        let otherNight = makeSession(
            startDate: calendar.date(byAdding: .day, value: -10, to: today) ?? today,
            endDate: calendar.date(byAdding: .day, value: -9, to: today) ?? today
        )
        #expect(useCase.selectNight(at: today, in: [otherNight]) == nil)
        #expect(useCase.selectNight(at: today, in: []) == nil)
    }

    // MARK: Regularity

    @Test
    func sleepRegularityDelegatesToTheSharedComputation() {
        let useCase = makeUseCase()
        // Fewer than 10 nights in the window yields no result.
        let fewNights = (0..<5).map { calendar.date(byAdding: .day, value: -$0, to: today) ?? today }
        #expect(
            useCase.sleepRegularity(
                sessionStartDates: fewNights,
                calendar: calendar,
                today: today
            ) == nil
        )
    }

    @Test
    func sleepRegularityComputesTheBedtimeSpreadOverEnoughNights() {
        let useCase = makeUseCase()
        // 12 nights with bedtimes spread by hours around midnight.
        let startDates = (0..<12).map { index -> Date in
            let day = calendar.date(byAdding: .day, value: -index, to: today) ?? today
            let hour = index % 2 == 0 ? 22 : 1
            return calendar.date(bySettingHour: hour, minute: 30, second: 0, of: day) ?? day
        }
        let result = useCase.sleepRegularity(
            sessionStartDates: startDates,
            calendar: calendar,
            today: today
        )
        #expect(result != nil)
        #expect(result?.nightCount == 12)
    }
}
