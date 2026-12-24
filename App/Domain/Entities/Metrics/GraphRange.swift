import Foundation

/// Chart range selector for the graph surfaces: day / week / month / year.
/// The windows are the documented rolling windows relative to the `now`
/// passed to ``startDate(now:)``: Day = the last 24 hours, Week = the last
/// 7 days, Month = the last 30 days, Year = the last 12 months.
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
            return now.addingTimeInterval(-7 * 24 * 60 * 60)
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
