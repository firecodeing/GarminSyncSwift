import Foundation
import Testing
@testable import GarminSyncIos

struct DateFormattersTests {
    private let date = Date(timeIntervalSince1970: 1_772_000_000)

    @Test
    func shortDateTimeUsesMediumDateAnd24HourTime() {
        #expect(DateFormatters.shortDateTime(date) == string(with: "MMM d, HH:mm"))
    }

    @Test
    func headerDateUsesShortMonthAndDay() {
        #expect(DateFormatters.headerDate(date) == string(with: "MMM d"))
    }

    @Test
    func lastSyncUsesMediumDateAndShortTimeStyles() {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short

        #expect(DateFormatters.lastSync(date) == formatter.string(from: date))
    }

    @Test
    func nightRangeJoinsStartAndEndWithWeekday() {
        let end = date.addingTimeInterval(8 * 3_600)

        #expect(
            DateFormatters.nightRange(start: date, end: end)
                == "\(string(with: "EEE, MMM d", of: date)) – \(string(with: "EEE, MMM d", of: end))"
        )
    }

    @Test
    func nightRangeWithoutEndReturnsStartOnly() {
        #expect(DateFormatters.nightRange(start: date, end: nil) == string(with: "EEE, MMM d", of: date))
    }

    @Test
    func rangeLabelJoinsFirstAndLastWithShortMonthAndDay() {
        let last = date.addingTimeInterval(6 * 24 * 3_600)

        #expect(
            DateFormatters.rangeLabel(first: date, last: last)
                == "\(string(with: "MMM d", of: date)) – \(string(with: "MMM d", of: last))"
        )
    }

    @Test
    func hourLabelUsesHourWithHSuffix() {
        #expect(DateFormatters.hourLabel(date) == string(with: "H'h'"))
    }

    @Test
    func timeOfDayUses24HourTime() {
        #expect(DateFormatters.timeOfDay(date) == string(with: "HH:mm"))
    }

    @Test
    func dayTitleUsesFullWeekdayMonthAndDay() {
        #expect(DateFormatters.dayTitle(date) == string(with: "EEEE, MMMM d"))
    }

    @Test
    func weekdayLabelUsesShortWeekday() {
        #expect(DateFormatters.weekdayLabel(date) == string(with: "EEE"))
    }

    @Test
    func monthLabelUsesShortMonth() {
        #expect(DateFormatters.monthLabel(date) == string(with: "MMM"))
    }

    @Test
    func barCaptionDayUsesWeekdayMonthAndDay() {
        #expect(DateFormatters.barCaptionDay(date) == string(with: "EEEE, MMM d"))
    }

    @Test
    func barCaptionMonthUsesFullMonthAndYear() {
        #expect(DateFormatters.barCaptionMonth(date) == string(with: "MMMM yyyy"))
    }

    @Test
    func hourTickLabelUses12HourClockWithMeridiem() throws {
        let calendar = Calendar.current
        let wholeHour = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 14))
        )
        #expect(DateFormatters.hourTickLabel(wholeHour) == string(with: "h a", of: wholeHour))
    }

    @Test
    func hourTickLabelIncludesMinutesWithRegularSpace() throws {
        let calendar = Calendar.current
        let quarterHour = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 14, minute: 15))
        )
        let label = DateFormatters.hourTickLabel(quarterHour)
        // Same rendering as the formatter with minutes, but with a regular
        // space instead of the narrow no-break space.
        let expected = string(with: "h:mm a", of: quarterHour)
            .replacingOccurrences(of: "\u{202F}", with: " ")
        #expect(label == expected)
        #expect(label.contains("2:15"))
        #expect(!label.contains("\u{202F}"))
    }

    private func string(with format: String, of date: Date? = nil) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = format
        return formatter.string(from: date ?? self.date)
    }
}
