import SwiftUI

/// Capsule status pill for Field Instrument screens: a tinted background
/// with the label in the tint's text-safe variant. The background opacity
/// is lower in dark appearance because the dark palette tints are brighter.
struct StatusPill: View {
    /// Palette tints available for pills. Each tint pairs its background
    /// color with the text-safe variant required for small text.
    enum Tint {
        case garminBlue
        case red
        case orange
        case green
        case indigo
        case amber
        case teal

        var background: Color {
            switch self {
            case .garminBlue:
                return FieldPalette.garminBlue
            case .red:
                return FieldPalette.red
            case .orange:
                return FieldPalette.orange
            case .green:
                return FieldPalette.green
            case .indigo:
                return FieldPalette.indigo
            case .amber:
                return FieldPalette.amber
            case .teal:
                return FieldPalette.teal
            }
        }

        /// Text-safe color for the pill label: `garminBlueText` and
        /// `orangeText` where the base tint is not safe for small text; the
        /// remaining tints are text-safe in both appearances already.
        var text: Color {
            switch self {
            case .garminBlue:
                return FieldPalette.garminBlueText
            case .orange:
                return FieldPalette.orangeText
            case .red, .green, .indigo, .amber, .teal:
                return background
            }
        }
    }

    let label: String
    let tint: Tint

    init(label: String, tint: Tint) {
        self.label = label
        self.tint = tint
    }

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text(label)
            .font(FieldType.label)
            .tracking(FieldType.labelTracking)
            .foregroundStyle(tint.text)
            .padding(.horizontal, FieldLayout.spacing12)
            .frame(minHeight: FieldLayout.pillHeight)
            .background(tint.background.opacity(backgroundOpacity), in: Capsule())
    }

    /// Lower opacity in dark appearance: the dark tints are brighter, so a
    /// fainter wash keeps the pill quiet against the dark surface.
    private var backgroundOpacity: Double {
        colorScheme == .dark ? 0.1 : 0.16
    }
}
