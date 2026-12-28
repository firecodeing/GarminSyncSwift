import SwiftUI

/// The dashboard's merged concentric goal gauge (Q15/Q16: "make the 2
/// guages merge them to 1.", "You should use the guage that is in the
/// ios project."), restyled to the PR #53 presentation: the 118 pt
/// concentric rings with a per-ring legend either beside them (the
/// default, used by the widget faces) or with its two rows side by
/// side below them (`detailsBelow`, the dashboard/summary screen).
///
/// Built on the SAME ring technique and documented geometry as
/// `GaugeRingView`: a hairline track circle plus arcs drawn via
/// `Circle().trim(from: 0, to:)` with `StrokeStyle` round line caps, the
/// whole gauge rotated −90 degrees so the arcs start at 12 o'clock —
/// never a conic-gradient or CSS-style flat-edge ring.
///
/// Geometry (documented in `VitalLayout`, shared with `GaugeRingView`
/// so the two cannot desync): 118 pt gauge; the outer arc is active
/// energy vs goal in the `battery` gold accent with a 10 pt stroke
/// (`gaugeStroke`); the inner arc is steps vs goal in the `energy`
/// green accent, concentric inside the outer arc with a 7 pt stroke
/// (`goalGaugeInnerStroke`). The legend carries each ring's uppercased
/// label in the ring's text-safe tint above a "value/goal" readout with
/// its unit caption; there is no center value, so a value is never
/// fabricated — a nil value or a non-positive goal renders an empty
/// track with an em-dash readout and the goal still visible. When both
/// ring values are nil, a "No synced data yet" caption renders below.
///
/// The arcs fill with a 0.9 s easeOut animation on appear unless the
/// caller opts out (`animatesAppear`, used by the widgets, whose
/// snapshot rendering may not run `onAppear` reliably) or the user
/// reduces motion. The gauge collapses into one VoiceOver element
/// announcing both goals, with the legend children ignored to avoid a
/// double announcement.
public struct GoalGaugeView: View {
    let activeEnergy: Int?
    let activeEnergyGoal: Int
    let steps: Int?
    let stepsGoal: Int
    let showsLegend: Bool
    /// False (default): the legend sits beside the rings; true: the
    /// two legend rows render side by side below the rings, centered
    /// beneath them (dashboard/summary screen).
    let detailsBelow: Bool
    let animatesAppear: Bool

    /// One legend ring: the localized label, the value against the goal,
    /// the unit caption, the ring stroke color (graphic accent) and the
    /// text-safe variant of that accent for the legend label (the raw
    /// accents are below the small-text contrast bar on the light card).
    struct Ring: Identifiable {
        let label: String
        let value: Int?
        let goal: Int
        let unit: String
        /// The ring stroke color.
        let color: Color
        /// The text-safe variant of `color` for the legend label.
        let labelColor: Color

        var id: String { label }

        /// The arc fill fraction: value ÷ goal clamped to 0...1; a nil
        /// value or a non-positive goal renders an empty track (0) —
        /// never a fabricated percent.
        var progress: Double {
            guard let value, goal > 0 else {
                return 0
            }
            return min(max(Double(value) / Double(goal), 0), 1)
        }
    }

    @State private var animate = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Public so the widget extension reuses the app's gauge (the medium
    /// readiness widget renders it in place of the score, the small
    /// activity widget in rings-only mode). `showsLegend` hides the
    /// per-ring legend rows (the small face keeps its own compact
    /// legend rows); `detailsBelow` places the two legend rows side by
    /// side below the rings instead of beside them; `animatesAppear`
    /// skips the appear fill animation.
    public init(
        activeEnergy: Int?,
        activeEnergyGoal: Int,
        steps: Int?,
        stepsGoal: Int,
        showsLegend: Bool = true,
        detailsBelow: Bool = false,
        animatesAppear: Bool = true
    ) {
        self.activeEnergy = activeEnergy
        self.activeEnergyGoal = activeEnergyGoal
        self.steps = steps
        self.stepsGoal = stepsGoal
        self.showsLegend = showsLegend
        self.detailsBelow = detailsBelow
        self.animatesAppear = animatesAppear
    }

    /// The inner (steps) ring frame: sized so that, with the circle
    /// inset by half its stroke, the visible band lands at the HTML
    /// geometry — the outer band 49-59, a 6 pt gap, then the inner band
    /// 36-43 (radii 54 and 39.5 of the 118 pt gauge).
    public static var innerRingSize: CGFloat {
        VitalLayout.gaugeSize - 2 * (VitalLayout.gaugeStroke + VitalLayout.goalGaugeInnerGap)
    }

    /// The trim fraction of an arc: value ÷ goal clamped to 0...1; nil
    /// for a nil value or a zero goal (an empty track).
    public static func fillFraction(value: Int?, goal: Int) -> Double? {
        guard let value, goal > 0 else {
            return nil
        }
        return min(max(Double(value) / Double(goal), 0), 1)
    }

    /// The legend readout "612/700". A nil value or a non-positive goal
    /// renders "—/700" — the goal stays visible, the missing value is
    /// never fabricated.
    public static func legendValueText(value: Int?, goal: Int) -> String {
        let goalText = NumberFormatters.integer(goal)
        guard let value, goal > 0 else {
            return "—/\(goalText)"
        }
        return "\(NumberFormatters.integer(value))/\(goalText)"
    }

    /// The rings, built outer-first: active energy on the outer arc in
    /// the `battery` gold family (unit "kcal"), steps on the inner arc
    /// in the `energy` green family (unit "steps"). Labels and units are
    /// localized — Presentation is the localizing layer.
    static func rings(
        activeEnergy: Int?,
        activeEnergyGoal: Int,
        steps: Int?,
        stepsGoal: Int
    ) -> [Ring] {
        [
            Ring(
                label: String(localized: "Active energy"),
                value: activeEnergy,
                goal: activeEnergyGoal,
                unit: String(localized: "kcal"),
                color: VitalPalette.battery,
                labelColor: VitalPalette.batteryText
            ),
            Ring(
                label: String(localized: "Steps"),
                value: steps,
                goal: stepsGoal,
                unit: String(localized: "steps"),
                color: VitalPalette.energy,
                labelColor: VitalPalette.energyText
            ),
        ]
    }

    /// The single VoiceOver value announcing both goals, e.g.
    /// "Active energy 612 of 700 kcal; steps 8,432 of 10,000". Nonisolated:
    /// a pure string builder, also called from non-UI contexts such as the
    /// widget's view model.
    public nonisolated static func accessibilityValue(
        activeEnergy: Int?,
        activeEnergyGoal: Int,
        steps: Int?,
        stepsGoal: Int
    ) -> String {
        let energy = activeEnergy.map { NumberFormatters.integer($0) } ?? "—"
        let stepValue = steps.map { NumberFormatters.integer($0) } ?? "—"
        return String(
            format: NSLocalizedString(
                "Active energy %@ of %@ kcal; steps %@ of %@",
                comment: "Goal gauge accessibility value: energy value/goal, steps value/goal"
            ),
            energy,
            NumberFormatters.integer(activeEnergyGoal),
            stepValue,
            NumberFormatters.integer(stepsGoal)
        )
    }

    /// The appear-fill scale: 1 when the caller opted out of the
    /// animation, the fill has run, or the user reduces motion; 0
    /// before the appear animation starts (the arcs then trim to
    /// nothing and the hairline tracks show).
    private var fillScale: Double {
        !animatesAppear || animate || reduceMotion ? 1 : 0
    }

    public var body: some View {
        let rings = Self.rings(
            activeEnergy: activeEnergy,
            activeEnergyGoal: activeEnergyGoal,
            steps: steps,
            stepsGoal: stepsGoal
        )
        return VStack(spacing: 10) {
            if !showsLegend {
                ringsView(rings)
            } else if detailsBelow {
                VStack(spacing: 10) {
                    ringsView(rings)
                    legendRowsBelow(rings)
                }
            } else {
                HStack(spacing: 22) {
                    ringsView(rings)
                    legendView(rings)
                }
            }
            if showsLegend && rings.allSatisfy({ $0.value == nil }) {
                Text(String(localized: "No synced data yet"))
                    .font(VitalType.caption)
                    .foregroundStyle(VitalPalette.ink3)
            }
        }
        // One combined VoiceOver element for both goals; the legend
        // children stay ignored so VoiceOver never double-announces.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Activity goals"))
        .accessibilityValue(
            Self.accessibilityValue(
                activeEnergy: activeEnergy,
                activeEnergyGoal: activeEnergyGoal,
                steps: steps,
                stepsGoal: stepsGoal
            )
        )
        .onAppear {
            guard !reduceMotion else {
                return
            }
            withAnimation(.easeOut(duration: 0.9)) {
                animate = true
            }
        }
    }

    /// The 118 pt concentric rings: the hairline tracks plus the two
    /// arcs. `rings` is built outer-first, so index 0 draws with the
    /// outer geometry and index 1 with the inner geometry.
    @ViewBuilder
    private func ringsView(_ rings: [Ring]) -> some View {
        ZStack {
            Circle()
                .inset(by: VitalLayout.gaugeStroke / 2)
                .stroke(VitalPalette.hairline, lineWidth: VitalLayout.gaugeStroke)
            Circle()
                .inset(by: VitalLayout.goalGaugeInnerStroke / 2)
                .stroke(VitalPalette.hairline, lineWidth: VitalLayout.goalGaugeInnerStroke)
                .frame(width: Self.innerRingSize, height: Self.innerRingSize)
            if rings.count == 2 {
                ringArc(
                    rings[0],
                    strokeWidth: VitalLayout.gaugeStroke,
                    frameSize: VitalLayout.gaugeSize
                )
                ringArc(
                    rings[1],
                    strokeWidth: VitalLayout.goalGaugeInnerStroke,
                    frameSize: Self.innerRingSize
                )
            }
        }
        .frame(width: VitalLayout.gaugeSize, height: VitalLayout.gaugeSize)
    }

    /// One arc: the ring's progress scaled by the appear-fill scale,
    /// drawn with the shared ring technique (round caps, −90° rotation,
    /// inset by half the stroke so the band stays inside its frame). A
    /// zero scaled fraction renders nothing, leaving the hairline track
    /// visible — an empty track, never a fabricated arc.
    @ViewBuilder
    private func ringArc(_ ring: Ring, strokeWidth: CGFloat, frameSize: CGFloat) -> some View {
        let fraction = ring.progress * fillScale
        if fraction > 0 {
            Circle()
                .inset(by: strokeWidth / 2)
                .trim(from: 0, to: fraction)
                .stroke(
                    ring.color,
                    style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .frame(width: frameSize, height: frameSize)
        }
    }

    /// The per-ring legend rows stacked as a vertical column: each
    /// ring's uppercased tracked label in the ring's text-safe tint
    /// above a "value/goal" readout with its unit caption. Used beside
    /// the rings (the default layout).
    @ViewBuilder
    private func legendView(_ rings: [Ring]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(rings) { ring in
                legendRow(ring)
            }
        }
    }

    /// The per-ring legend rows side by side below the rings
    /// (`detailsBelow`): both rows render beside each other, centered
    /// beneath the gauge by the surrounding VStack, instead of stacked
    /// as a vertical column.
    @ViewBuilder
    private func legendRowsBelow(_ rings: [Ring]) -> some View {
        HStack(alignment: .top, spacing: 16) {
            ForEach(rings) { ring in
                legendRow(ring)
            }
        }
    }

    @ViewBuilder
    private func legendRow(_ ring: Ring) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(ring.label.uppercased())
                .font(VitalType.gaugeRingLabel)
                .tracking(0.6)
                .foregroundStyle(ring.labelColor)
            HStack(spacing: 4) {
                Text(Self.legendValueText(value: ring.value, goal: ring.goal))
                    .font(VitalType.metric)
                    .monospacedDigit()
                    .foregroundStyle(VitalPalette.ink)
                Text(ring.unit)
                    .font(VitalType.gaugeUnit)
                    .foregroundStyle(VitalPalette.ink3)
            }
        }
    }
}
