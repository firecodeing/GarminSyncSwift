import Foundation

/// Pure duration formatters shared by the screens, in the three variants
/// currently used across the sleep, stress and dashboard surfaces.
enum DurationFormatters {
    /// Long variant, e.g. "7 hr 33 min" or "33 min" — sleep headers and
    /// averages.
    static func long(_ interval: TimeInterval) -> String {
        let totalMinutes = Int((interval / 60).rounded())
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return "\(hours) hr \(minutes) min"
        }
        return "\(minutes) min"
    }

    /// Detailed variant, e.g. "1h 05m" or "5m" — sleep and stress captions.
    static func detailed(_ interval: TimeInterval) -> String {
        let totalMinutes = Int((interval / 60).rounded())
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return String(format: "%dh %02dm", hours, minutes)
        }
        return "\(minutes)m"
    }

    /// Compact variant, e.g. "1h12m" or "24m" — the dashboard sleep card.
    static func compact(_ interval: TimeInterval) -> String {
        let totalMinutes = Int((interval / 60).rounded())
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return String(format: "%dh%02dm", hours, minutes)
        }
        return "\(minutes)m"
    }
}
