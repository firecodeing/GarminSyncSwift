import SwiftUI

/// Capsule status pill for Field Instrument screens: a tinted background
/// with the label in `FieldPalette.labelPrimary`. The label always uses the
/// primary text color so the small label keeps WCAG AA 4.5:1 contrast
/// against the tinted capsule in both appearances (locked by
/// `FieldPaletteContrastTests`). The background opacity is lower in dark
/// appearance because the dark palette tints are brighter.
struct StatusPill: View {
    /// Palette tints available for pills. Each tint provides the capsule
    /// background color; the label color is always `FieldPalette.labelPrimary`.
    enum Tint: CaseIterable {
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
            .foregroundStyle(FieldPalette.labelPrimary)
            .padding(.horizontal, FieldLayout.spacing12)
            .frame(minHeight: FieldLayout.pillHeight)
            .background(
                tint.background.opacity(Self.backgroundOpacity(isDark: colorScheme == .dark)),
                in: Capsule()
            )
    }

    /// Lower opacity in dark appearance: the dark tints are brighter, so a
    /// fainter wash keeps the pill quiet against the dark surface.
    static func backgroundOpacity(isDark: Bool) -> Double {
        isDark ? 0.1 : 0.16
    }
}
