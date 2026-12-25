import SwiftUI

/// The single-value ring gauge (the Insights readiness card): a
/// hairline track circle with the `ready` accent arc drawn via
/// `Circle().trim` with `StrokeStyle` round line caps, rotated −90
/// degrees so the arc starts at 12 o'clock; the score in the hero type
/// plus an "of 100" caption. Static by design — no fill animation. A
/// nil score renders the empty hairline track with an em-dash value —
/// never a zero-filled arc or invented digits. Sized by the documented
/// fixed geometry of `VitalLayout` (118 pt gauge, 10 pt stroke) shared
/// with `GoalGaugeView`, so the two rings cannot desync.
struct GaugeRingView: View {
    let score: Int?

    /// The fill fraction of the arc for a score, clamped to 0...1.
    static func fillFraction(score: Int) -> Double {
        min(max(Double(score) / 100, 0), 1)
    }

    /// The value the ring displays: the score, or an em dash for a nil
    /// score.
    static func displayedValue(score: Int?) -> String {
        guard let score else {
            return "—"
        }
        return "\(score)"
    }

    var body: some View {
        ZStack {
            Circle()
                // Inset by half the stroke so the track's outer edge
                // stays inside the 118 pt frame.
                .inset(by: VitalLayout.gaugeStroke / 2)
                .stroke(VitalPalette.hairline, lineWidth: VitalLayout.gaugeStroke)
            if let score {
                Circle()
                    // Inset by half the stroke so the arc stays inside
                    // the frame, matching the track's geometry.
                    .inset(by: VitalLayout.gaugeStroke / 2)
                    .trim(from: 0, to: Self.fillFraction(score: score))
                    .stroke(
                        VitalPalette.ready,
                        style: StrokeStyle(lineWidth: VitalLayout.gaugeStroke, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 0) {
                Text(Self.displayedValue(score: score))
                    .font(VitalType.hero)
                    .monospacedDigit()
                    .foregroundStyle(VitalPalette.ink)
                Text("of 100")
                    .font(VitalType.caption)
                    .monospacedDigit()
                    .foregroundStyle(VitalPalette.ink3)
            }
        }
        .frame(width: VitalLayout.gaugeSize, height: VitalLayout.gaugeSize)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Readiness"))
        .accessibilityValue(accessibilityValue)
    }

    /// The VoiceOver value: "72 of 100", or the em-dash empty state.
    private var accessibilityValue: String {
        guard let score else {
            return "—"
        }
        return String(
            format: NSLocalizedString(
                "%d of 100",
                comment: "Readiness gauge score out of 100"
            ),
            score
        )
    }
}
