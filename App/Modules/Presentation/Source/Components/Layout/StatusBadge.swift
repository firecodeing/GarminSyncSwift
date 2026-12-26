import SwiftUI

/// Capsule status badge of the Vital redesign: 12 pt bold text on the
/// text-safe accent over a 14 % accent wash — good, warn and info
/// variants plus a metric-accent variant carrying metric identity. The
/// text always uses the text-safe accent so the small label keeps WCAG
/// AA 4.5:1 contrast against the wash in both appearances.
struct StatusBadge: View, Equatable {
    /// The badge variants. The metric-accent variant carries metric
    /// identity; the fixed variants are the mockup's good/warn/info trio.
    enum Tint: Equatable {
        case good
        case warn
        case info
        case accent(MetricAccent)
    }

    let text: String
    let tint: Tint

    /// The wash opacity over the accent behind the label.
    static let washOpacity = 0.14

    init(text: String, tint: Tint) {
        self.text = text
        self.tint = tint
    }

    var body: some View {
        Text(text)
            .font(VitalType.pill)
            .foregroundStyle(labelColor)
            // The HTML `.pill` sizing: a 3 x 10 pt padding-based capsule
            // (no fixed height) — roughly 20 pt tall at the 12 pt size.
            .padding(.vertical, 3)
            .padding(.horizontal, 10)
            .background(accent.opacity(Self.washOpacity), in: Capsule())
    }

    /// The accent carrying the badge's identity.
    private var accent: Color {
        switch tint {
        case .good:
            return VitalPalette.good
        case .warn:
            return VitalPalette.stress
        case .info:
            return VitalPalette.ready
        case .accent(let metric):
            return metric.color
        }
    }

    /// The text-safe accent for the small bold label.
    private var labelColor: Color {
        switch tint {
        case .good:
            // The good accent shares the energy hue family.
            return VitalPalette.energyText
        case .warn:
            return VitalPalette.stressText
        case .info:
            return VitalPalette.readyText
        case .accent(let metric):
            return metric.textSafeColor
        }
    }
}
