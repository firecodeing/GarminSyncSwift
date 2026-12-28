import Foundation

/// Shared day-navigation window clamping of the detail screens: the
/// selected day is clamped to the window (today at the next edge, the
/// window start at the previous edge), and the next/previous buttons
/// disable at the edges. Each screen keeps its own window length
/// (months or days back); the clamping rules live here so the screens
/// never drift apart.
struct DayNavigationWindow {
    /// The window length: months or days back from today's start of day.
    enum Length: Equatable {
        case months(Int)
        case days(Int)
    }

    let length: Length
    let calendar: Calendar

    init(monthsBack: Int, calendar: Calendar = .current) {
        length = .months(monthsBack)
        self.calendar = calendar
    }

    init(daysBack: Int, calendar: Calendar = .current) {
        length = .days(daysBack)
        self.calendar = calendar
    }

    /// The start of the navigation window: today minus the window
    /// length, at the start of the day.
    var start: Date {
        let today = calendar.startOfDay(for: Date())
        switch length {
        case .months(let months):
            return calendar.date(byAdding: .month, value: -months, to: today) ?? today
        case .days(let days):
            return calendar.date(byAdding: .day, value: -days, to: today) ?? today
        }
    }

    /// Clamps `date` into the window: start of day, no earlier than the
    /// window start, no later than today.
    func clamp(_ date: Date) -> Date {
        let day = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: Date())
        return min(max(day, start), today)
    }

    /// Next-day is disabled at today.
    func canGoNext(from selectedDate: Date) -> Bool {
        calendar.startOfDay(for: selectedDate) < calendar.startOfDay(for: Date())
    }

    /// Previous-day is disabled at the window start.
    func canGoPrevious(from selectedDate: Date) -> Bool {
        calendar.startOfDay(for: selectedDate) > start
    }
}
