import Domain
import SwiftUI

/// Single ring gauge for the Training Readiness Score, in the
/// ActivityRingsView drawing style: a faint full track plus a progress arc
/// from twelve o'clock, colored by band, with the score centered and the
/// band label below. Honors reduce motion like ActivityRingsView. The
/// enclosing card provides the surface, so this component sets no background
/// color and stays visible in light and dark appearances.
struct ReadinessRingView: View {
    let score: Int
    let band: ReadinessBand

    private static let lineWidth: CGFloat = 14
    private static let ringSize: CGFloat = 140

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                ringShape(progress: progress * fillScale)
                Text("\(score)")
                    .font(.system(size: 34, weight: .bold).monospacedDigit())
            }
            .frame(width: Self.ringSize, height: Self.ringSize)
            Text(bandLabel)
                .font(.caption.weight(.semibold))
                .foregroundStyle(bandColor)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.9)) {
                animate = true
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
    }

    /// Fill fraction clamped to [0, 1].
    private var progress: Double {
        min(max(Double(score) / 100, 0), 1)
    }

    /// Fill multiplier for the appear animation: 0 until the animation runs,
    /// 1 after — or immediately when reduce motion is enabled.
    private var fillScale: Double {
        animate || reduceMotion ? 1 : 0
    }

    private var bandColor: Color {
        switch band {
        case .ready:
            return FieldPalette.green
        case .moderate:
            return FieldPalette.amber
        case .recover:
            return FieldPalette.red
        }
    }

    private var bandLabel: String {
        switch band {
        case .ready:
            return String(localized: "Ready")
        case .moderate:
            return String(localized: "Moderate")
        case .recover:
            return String(localized: "Recover")
        }
    }

    private var accessibilityLabel: String {
        String(
            format: NSLocalizedString(
                "Training readiness %d of 100, %@",
                comment: "Readiness ring accessibility label"
            ),
            score,
            bandLabel
        )
    }

    /// Faint full track plus the progress arc starting at twelve o'clock.
    /// The track uses the shared divider color so the ring sits quietly on
    /// the page background.
    private func ringShape(progress: Double) -> some View {
        ZStack {
            Circle()
                .stroke(FieldPalette.labelSecondary.opacity(0.2), lineWidth: Self.lineWidth)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    bandColor,
                    style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
        }
    }
}
