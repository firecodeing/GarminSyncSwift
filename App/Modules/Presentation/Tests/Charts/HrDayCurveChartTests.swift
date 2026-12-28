import Foundation
import Testing
@testable import Domain
@testable import Presentation

/// Locks the day heart-rate curve's x domain: the full selected day,
/// start-of-day to start-of-the-next-day (the HTML `drawHrCurve` maps
/// the whole day across the full plot width) — never an auto-fit of the
/// sampled range, which left the line detached from the time axis when
/// the day was only partly sampled.
struct HrDayCurveChartTests {
    @Test
    func dayDomainSpansTheFullAnchorDay() throws {
        let calendar = Calendar.current
        let anchor = try #require(
            calendar.date(
                from: DateComponents(year: 2025, month: 6, day: 10, hour: 14, minute: 30)
            )
        )
        let domain = HrDayCurveChart.dayDomain(containing: anchor)

        let expectedStart = try #require(
            calendar.date(from: DateComponents(year: 2025, month: 6, day: 10, hour: 0, minute: 0))
        )
        let expectedEnd = try #require(
            calendar.date(from: DateComponents(year: 2025, month: 6, day: 11, hour: 0, minute: 0))
        )
        #expect(domain.lowerBound == expectedStart)
        #expect(domain.upperBound == expectedEnd)
    }

    @Test
    func dayDomainContainsEveryPointOfTheDay() throws {
        let calendar = Calendar.current
        let anchor = try #require(
            calendar.date(from: DateComponents(year: 2025, month: 6, day: 10, hour: 14, minute: 30))
        )
        let domain = HrDayCurveChart.dayDomain(containing: anchor)
        // A partially sampled day still spans the whole 24 hours.
        #expect(domain.lowerBound < anchor)
        #expect(domain.upperBound > anchor)
        #expect(domain.upperBound.timeIntervalSince(domain.lowerBound) == 86_400)
    }

    @Test
    @MainActor
    func timeAxisLabelsIncludeDayHoursAndEndOfDay() throws {
        let calendar = Calendar.current
        let anchor = try #require(
            calendar.date(from: DateComponents(year: 2025, month: 6, day: 10, hour: 14, minute: 30))
        )
        let labels = HrDayCurveChart.timeAxisLabels(from: anchor)
        let day = calendar.startOfDay(for: anchor)

        // Midnight and 3:00 join the 6 / 10 / 14 / 18 / 21 hour labels.
        let expectedHours = [0, 3, 6, 10, 14, 18, 21]
        #expect(labels.count == expectedHours.count + 1)
        for (index, hour) in expectedHours.enumerated() {
            let expected = try #require(calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day))
            #expect(labels[index] == expected)
        }
        // The final label is the end-of-day 23:59 (23:59:59).
        let endOfDay = try #require(labels.last)
        #expect(endOfDay == calendar.date(byAdding: .second, value: 86_399, to: day))
        #expect(calendar.component(.hour, from: endOfDay) == 23)
        #expect(calendar.component(.minute, from: endOfDay) == 59)
    }
}
