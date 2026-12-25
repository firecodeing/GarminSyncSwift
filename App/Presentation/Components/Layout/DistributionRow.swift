import SwiftUI

/// One stage-distribution row of the sleep detail page: a color chip, the
/// stage name, a proportional 9 pt bar on the `tint` track, and the
/// right-aligned duration with its share of the night on the same line
/// (the HTML `.dist-row`: "1 h 36 m 21%"). One accessibility element
/// combining name, duration and share.
struct DistributionRow: View {
    let name: String
    let color: Color
    let duration: String
    /// The share of the night this stage covers, 0...1.
    let share: Double

    /// The bar drawing height, per the mockup.
    static let barHeight: CGFloat = 9

    init(name: String, color: Color, duration: String, share: Double) {
        self.name = name
        self.color = color
        self.duration = duration
        self.share = min(max(share, 0), 1)
    }

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 4)
                .fill(color)
                .frame(width: 12, height: 12)
            Text(name)
                .font(VitalType.takeaway)
                .foregroundStyle(VitalPalette.ink)
                .frame(width: 68, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(VitalPalette.tint)
                    Capsule()
                        .fill(color)
                        .frame(width: geo.size.width * share)
                }
            }
            .frame(height: Self.barHeight)
            // Duration and share on one line (the HTML puts the share
            // span inline inside the duration cell, right-aligned).
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(duration)
                    .font(VitalType.takeaway.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(VitalPalette.ink)
                Text("\(Int((share * 100).rounded()))%")
                    .font(VitalType.caption)
                    .monospacedDigit()
                    .foregroundStyle(VitalPalette.ink3)
            }
            .frame(minWidth: 52, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(
            String(
                format: NSLocalizedString(
                    "%@, %d%%",
                    comment: "Distribution row: duration and share percent"
                ),
                duration,
                Int((share * 100).rounded())
            )
        )
    }
}
