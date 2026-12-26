import Foundation

/// Chart range selector for the graph surfaces: day / week / month / year.
/// Day = the last 24 hours. Week = the calendar week of `now` (the seven
/// days from the start of `now`−6, matching the charts' full-week domain —
/// never a rolling 7×24h window, so no sample plots outside the visible
/// week while still counting toward the stats). Month = the last 30 days,
/// Year = the last 12 months.
public enum GraphRange: String, CaseIterable, Sendable {
    case day
    case week
    case month
    case year

    /// Short switcher label: "D", "W", "M", "Y".
    public var shortLabel: String {
        switch self {
        case .day:
            return "D"
        case .week:
            return "W"
        case .month:
            return "M"
        case .year:
            return "Y"
        }
    }

    /// Start of the range window relative to `now`.
    public func startDate(now: Date) -> Date {
        switch self {
        case .day:
            return now.addingTimeInterval(-24 * 60 * 60)
        case .week:
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: now)
            return calendar.date(byAdding: .day, value: -6, to: today) ?? now
        case .month:
            return now.addingTimeInterval(-30 * 24 * 60 * 60)
        case .year:
            return Calendar.current.date(byAdding: .month, value: -12, to: now) ?? now
        }
    }

    /// Human-readable window title, e.g. "Last 7 days".
    public var title: String {
        switch self {
        case .day:
            return "Last 24 hours"
        case .week:
            return "Last 7 days"
        case .month:
            return "Last 30 days"
        case .year:
            return "Last 12 months"
        }
    }
}
