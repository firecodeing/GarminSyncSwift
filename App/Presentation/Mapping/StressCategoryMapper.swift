import Foundation

/// Maps a Garmin stress score to its category label.
/// Garmin ranges: Rest 0-25, Low 26-50, Medium 51-75, High 76-100.
/// The band colors of the stress charts come from `StressBandColor`,
/// which follows the same edges with the Vital palette tokens.
enum StressCategoryMapper {
    static func label(for score: Int) -> String {
        switch score {
        case ...25:
            return String(localized: "rest")
        case 26...50:
            return String(localized: "low")
        case 51...75:
            return String(localized: "medium")
        default:
            return String(localized: "high")
        }
    }
}
