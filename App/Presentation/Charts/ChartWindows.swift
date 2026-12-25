import Foundation

/// Fixed x domains of the range charts: a week graph always spans its
/// full window — the 7 calendar days ending today, empty days included
/// as gaps — never auto-fitting the axis to the days that happen to
/// have data (user amendment: "if it is a week graph, always show the
/// full week, also when there is no data from the full week").
enum ChartWindows {
    /// The full-week x domain: the 7 calendar days ending today, plus
    /// the remainder of today so a session or sample starting this
    /// evening still lands inside the domain.
    static func weekDomain(now: Date = Date(), calendar: Calendar = .current) -> ClosedRange<Date> {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        return start...max(end, now)
    }
}
