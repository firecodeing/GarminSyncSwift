import Foundation

/// Pure date formatters shared by the screens. Each function builds the
/// formatter for one call-site variant so the format strings stay next to
/// their single source instead of being duplicated across views.
enum DateFormatters {
    /// Header subtitle date, e.g. "Mar 4".
    static func headerDate(_ date: Date) -> String {
        string(from: date, format: "MMM d")
    }

    /// Last-sync date with medium date and short time style.
    static func lastSync(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    /// Range label of the loaded sessions, e.g. "Mar 3 – Mar 9".
    static func rangeLabel(first: Date, last: Date) -> String {
        "\(string(from: first, format: "MMM d")) – \(string(from: last, format: "MMM d"))"
    }

    /// Time of day, e.g. "14:05" — hypnogram block captions.
    static func timeOfDay(_ date: Date) -> String {
        string(from: date, format: "HH:mm")
    }

    /// Day title of the stress date navigation, e.g. "Saturday, March 16".
    static func dayTitle(_ date: Date) -> String {
        string(from: date, format: "EEEE, MMMM d")
    }

    /// Weekday label of a stacked sleep bar, e.g. "Mon".
    static func weekdayLabel(_ date: Date) -> String {
        string(from: date, format: "EEE")
    }

    private static func string(from date: Date, format: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}
