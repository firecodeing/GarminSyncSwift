import SwiftUI

/// Concentric activity rings with a legend, in the syxUI style: the rings sit
/// on the left and a per-ring legend on the right. The caller passes exactly
/// two rings, outermost first (Move, then Exercise). A ring whose value is nil
/// renders an empty track and shows "—" in the legend — missing data is never
/// fabricated. When no ring has data, a caption explains why below the rings.
/// The enclosing card provides the surface, so this component sets no
/// background color and stays visible in light and dark appearances.
struct ActivityRingsView: View {
    /// Daily ring goals and tints. The dashboard call site references these
    /// when building the rings, so goals and colors live in one place.
    static let moveGoalCalories = 350.0
    static let exerciseGoalMinutes = 30.0
    static let moveRingColor = Color(red: 0.98, green: 0.15, blue: 0.35)
    static let exerciseRingColor = Color(red: 0.60, green: 0.94, blue: 0.15)

    private static let lineWidth: CGFloat = 14
    private static let ringSpacing: CGFloat = 5
    private static let ringsFrameSize: CGFloat = 118

    let rings: [Ring]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 22) {
                ZStack {
                    ForEach(Array(rings.enumerated()), id: \.element.id) { index, ring in
                        ringShape(progress: ring.progress * fillScale, color: ring.color)
                            .padding(CGFloat(index) * (Self.lineWidth + Self.ringSpacing))
                    }
                }
                .frame(width: Self.ringsFrameSize, height: Self.ringsFrameSize)

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(rings) { ring in
                        legendRow(for: ring)
                    }
                }
            }

            if !hasData {
                Text("No synced data yet")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.9)) {
                animate = true
            }
        }
    }

    /// One ring's data. `value` is nil when the day has no synced sample for
    /// this ring; nil renders as missing, never as a fabricated number.
    /// `id` is derived from `label` (unique per ring: "Move", "Exercise") so
    /// ForEach preserves view identity across recomputes — a fresh UUID per
    /// instance would tear down and rebuild the ring views, truncating the
    /// appear animation when data refreshes mid-animation.
    struct Ring: Identifiable {
        let label: String
        let value: Double?
        let goal: Double
        let unit: String
        let color: Color

        var id: String { label }

        /// Fill fraction clamped to [0, 1]. Missing data, a non-positive goal,
        /// or a negative value render as an empty ring.
        var progress: Double {
            guard let value, goal > 0 else { return 0 }
            return min(max(value / goal, 0), 1)
        }
    }

    /// True when at least one ring carries a synced value.
    private var hasData: Bool {
        rings.contains { $0.value != nil }
    }

    /// Fill multiplier for the appear animation: 0 until the animation runs,
    /// 1 after — or immediately when reduce motion is enabled.
    private var fillScale: Double {
        animate || reduceMotion ? 1 : 0
    }

    /// One legend row: the uppercased, tracked label in the ring's tint above
    /// a "value/goal" + unit line. Combined into a single accessibility element.
    private func legendRow(for ring: Ring) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(ring.label.uppercased())
                .font(.system(size: 9, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(ring.color)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(valueText(for: ring))
                    .font(.system(size: 15, weight: .semibold).monospacedDigit())
                Text(ring.unit)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(legendAccessibilityLabel(for: ring))
    }

    /// "value/goal" with Int formatting; "—" keeps the goal visible when the
    /// ring has no synced data (e.g. "—/350").
    private func valueText(for ring: Ring) -> String {
        guard let value = ring.value else { return "—/\(Int(ring.goal))" }
        return "\(Int(value))/\(Int(ring.goal))"
    }

    private func legendAccessibilityLabel(for ring: Ring) -> String {
        guard ring.value != nil else { return "\(ring.label): no synced data" }
        return "\(ring.label): \(valueText(for: ring)) \(ring.unit)"
    }

    /// One ring: a faint full track plus the progress arc starting at twelve
    /// o'clock. The stroke is centered on the circle path, so the outermost
    /// ring's stroke extends half a line width past the frame.
    private func ringShape(progress: Double, color: Color) -> some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.18), lineWidth: Self.lineWidth)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    color,
                    style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
        }
    }
}
