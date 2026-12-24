import SwiftUI

/// Maps a Garmin stress score to its category label and color.
/// Garmin ranges: Rest 0-25, Low 26-50, Medium 51-75, High 76-100.
/// Colors come from the Field Instrument palette so the gauge, the
/// color-coded timeline bars and the legends share the token tints.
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

    static func color(for score: Int) -> Color {
        switch score {
        case ...25:
            return FieldPalette.green
        case 26...50:
            return FieldPalette.amber
        case 51...75:
            return FieldPalette.orange
        default:
            return FieldPalette.red
        }
    }
}
