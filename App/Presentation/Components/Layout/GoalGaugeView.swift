import SwiftUI

/// The dashboard's merged concentric goal gauge (Q15/Q16: "make the 2
/// guages merge them to 1.", "You should use the guage that is in the
/// ios project."), built on the SAME ring technique and documented
/// geometry as `GaugeRingView`: a hairline track circle plus arcs drawn
/// via `Circle().trim(from: 0, to:)` with `StrokeStyle` round line
/// caps, the whole gauge rotated −90 degrees so the arcs start at 12
/// o'clock — never a conic-gradient or CSS-style flat-edge ring.
///
/// Geometry (documented in `VitalLayout`, shared with `GaugeRingView`
/// so the two cannot desync): 118 pt gauge; the outer arc is active
/// energy vs goal in the `battery` gold accent with a 10 pt stroke
/// (`gaugeStroke`); the inner arc is steps vs goal in the `energy`
/// green accent, concentric inside the outer arc with a 7 pt stroke
/// (`goalGaugeInnerStroke`). The active-energy value sits inside the
/// ring with a small unit caption; the two-item legend is rendered by
/// the caller beneath it. Each arc's trim fraction is value ÷ goal
/// clamped to 0...1 (capped at 100 %); a nil value or a zero goal
/// renders an empty hairline track with an em-dash value — never a
/// fabricated percent. Static (no animation).
public struct GoalGaugeView: View {
    let activeEnergy: Int?
    let activeEnergyGoal: Int
    let steps: Int?
    let stepsGoal: Int

    /// Public so the widget extension reuses the app's gauge (the medium
    /// readiness widget renders it in place of the score).
    public init(activeEnergy: Int?, activeEnergyGoal: Int, steps: Int?, stepsGoal: Int) {
        self.activeEnergy = activeEnergy
        self.activeEnergyGoal = activeEnergyGoal
        self.steps = steps
        self.stepsGoal = stepsGoal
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

    /// The value the gauge center displays: the active-energy value with
    /// a percent is never fabricated — nil or a zero goal renders an em
    /// dash.
    public static func displayedValue(activeEnergy: Int?, activeEnergyGoal: Int) -> String {
        guard let activeEnergy, activeEnergyGoal > 0 else {
            return "—"
        }
        return NumberFormatters.integer(activeEnergy)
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

    public var body: some View {
        ZStack {
            outerTracks
            if let energyFraction = Self.fillFraction(value: activeEnergy, goal: activeEnergyGoal) {
                Circle()
                    // Inset by half the stroke so the arc's outer edge
                    // stays inside the 118 pt frame (visible band
                    // 49-59, the HTML radius 54 arc).
                    .inset(by: VitalLayout.gaugeStroke / 2)
                    .trim(from: 0, to: energyFraction)
                    .stroke(
                        VitalPalette.battery,
                        style: StrokeStyle(lineWidth: VitalLayout.gaugeStroke, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }
            innerTracks
            if let stepsFraction = Self.fillFraction(value: steps, goal: stepsGoal) {
                Circle()
                    // Inset by half the stroke so the arc stays inside
                    // its frame (visible band 36-43, the HTML radius
                    // 39.5 arc).
                    .inset(by: VitalLayout.goalGaugeInnerStroke / 2)
                    .trim(from: 0, to: stepsFraction)
                    .stroke(
                        VitalPalette.energy,
                        style: StrokeStyle(lineWidth: VitalLayout.goalGaugeInnerStroke, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: Self.innerRingSize, height: Self.innerRingSize)
            }
            VStack(spacing: 0) {
                Text(Self.displayedValue(activeEnergy: activeEnergy, activeEnergyGoal: activeEnergyGoal))
                    // HTML gauge center: 19 pt bold value with a 9 pt
                    // ink3 unit caption, both Dynamic-Type scaled.
                    .font(VitalType.gaugeValue)
                    .monospacedDigit()
                    .foregroundStyle(VitalPalette.ink)
                Text("kcal")
                    .font(VitalType.gaugeUnit)
                    .foregroundStyle(VitalPalette.ink3)
            }
        }
        .frame(width: VitalLayout.gaugeSize, height: VitalLayout.gaugeSize)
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
    }

    /// The hairline tracks: the outer full circle plus the inner
    /// concentric circle, each inset by half its stroke so every ring
    /// stays inside the 118 pt frame.
    private var outerTracks: some View {
        Circle()
            .inset(by: VitalLayout.gaugeStroke / 2)
            .stroke(VitalPalette.hairline, lineWidth: VitalLayout.gaugeStroke)
    }

    private var innerTracks: some View {
        Circle()
            .inset(by: VitalLayout.goalGaugeInnerStroke / 2)
            .stroke(VitalPalette.hairline, lineWidth: VitalLayout.goalGaugeInnerStroke)
            .frame(width: Self.innerRingSize, height: Self.innerRingSize)
    }
}
