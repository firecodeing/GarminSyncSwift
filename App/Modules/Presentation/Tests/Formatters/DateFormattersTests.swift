import Foundation
import Testing
@testable import Presentation

struct DateFormattersTests {
    private let date = Date(timeIntervalSince1970: 1_772_000_000)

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
    func rangeLabelJoinsFirstAndLastWithShortMonthAndDay() {
        let last = date.addingTimeInterval(6 * 24 * 3_600)

        #expect(
            DateFormatters.rangeLabel(first: date, last: last)
                == "\(string(with: "MMM d", of: date)) – \(string(with: "MMM d", of: last))"
        )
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

    private func string(with format: String, of date: Date? = nil) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = format
        return formatter.string(from: date ?? self.date)
    }
}
