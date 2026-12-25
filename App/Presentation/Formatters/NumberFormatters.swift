import Foundation

/// Pure number formatters shared by the screens.
public enum NumberFormatters {
    /// Decimal with at most 1 fraction digit, e.g. "12.5".
    public static func decimal1(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 1
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// Integer with grouping separators, e.g. "12,345".
    public static func integer(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// Decimal with at most 0 fraction digits, e.g. "42".
    public static func decimal0(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// Distance in meters, e.g. "1.2 km" or "800 m".
    public static func distance(_ meters: Double) -> String {
        if meters >= 1000 {
            return "\(decimal1(meters / 1000)) km"
        }
        return "\(Int(meters)) m"
    }
}
