import Foundation

/// Pure date formatters shared by the screens. Each function builds the
/// formatter for one call-site variant so the format strings stay next to
/// their single source instead of being duplicated across views.
enum DateFormatters {
    /// Short date-time, e.g. "Mar 4, 14:05" — detail screen header subtitles.
    static func shortDateTime(_ date: Date) -> String {
        string(from: date, format: "MMM d, HH:mm")
    }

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

    /// Night range of a sleep session, e.g. "Mon, Mar 3 – Tue, Mar 4".
    static func nightRange(start: Date, end: Date?) -> String {
        let startText = string(from: start, format: "EEE, MMM d")
        guard let end else { return startText }
        return "\(startText) – \(string(from: end, format: "EEE, MMM d"))"
    }

    /// Range label of the loaded sessions, e.g. "Mar 3 – Mar 9".
    static func rangeLabel(first: Date, last: Date) -> String {
        "\(string(from: first, format: "MMM d")) – \(string(from: last, format: "MMM d"))"
    }

    /// Hour label of a stress timeline bar, e.g. "13h".
    static func hourLabel(_ date: Date) -> String {
        string(from: date, format: "H'h'")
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

    /// Month label of a yearly stacked sleep bar, e.g. "Mar".
    static func monthLabel(_ date: Date) -> String {
        string(from: date, format: "MMM")
    }

    /// Bar-caption date of a daily stacked sleep bar, e.g. "Monday, Mar 3".
    static func barCaptionDay(_ date: Date) -> String {
        string(from: date, format: "EEEE, MMM d")
    }

    /// Bar-caption date of a monthly stacked sleep bar, e.g. "March 2026".
    static func barCaptionMonth(_ date: Date) -> String {
        string(from: date, format: "MMMM yyyy")
    }

    /// Hour tick label of the hypnogram axis, e.g. "2 PM" or "2:15 PM" —
    /// minutes are included when non-zero (15-minute grid), with a regular
    /// space instead of the formatter's narrow no-break space.
    static func hourTickLabel(_ date: Date) -> String {
        let hasMinutes = Calendar.current.component(.minute, from: date) != 0
        let format = hasMinutes ? "h:mm a" : "h a"
        return string(from: date, format: format).replacingOccurrences(of: "\u{202F}", with: " ")
    }

    private static func string(from date: Date, format: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}
