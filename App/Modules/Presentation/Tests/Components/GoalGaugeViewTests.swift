import SwiftUI
import Testing
import UIKit
@testable import Domain
@testable import Presentation

/// Locks the merged goal gauge (AC-T6, AC-T3): both arcs clamp their
/// trim fractions to 0...1, a nil value or a zero goal renders empty
/// hairline tracks with an em-dash legend readout (never a fabricated
/// percent), the geometry matches the documented `VitalLayout` constants
/// shared with `GaugeRingView` (118 pt, outer stroke 10, inner stroke 7),
/// the rings are built outer-first in the shared battery/energy accents,
/// and the gauge collapses into one VoiceOver element announcing both
/// goals.
@MainActor
struct GoalGaugeViewTests {
    @Test
    func fillFractionClampsToZeroToOne() {
        #expect(GoalGaugeView.fillFraction(value: 612, goal: 700) == 612.0 / 700.0)
        #expect(GoalGaugeView.fillFraction(value: 8432, goal: 10_000) == 0.8432)
        #expect(GoalGaugeView.fillFraction(value: 1400, goal: 700) == 1)
        #expect(GoalGaugeView.fillFraction(value: -5, goal: 700) == 0)
    }

    @Test
    func nilValueOrZeroGoalYieldsNoFraction() {
        #expect(GoalGaugeView.fillFraction(value: nil, goal: 700) == nil)
        #expect(GoalGaugeView.fillFraction(value: 612, goal: 0) == nil)
        #expect(GoalGaugeView.fillFraction(value: nil, goal: 0) == nil)
    }

    @Test
    func legendValueTextFormatsValueOverGoal() {
        #expect(GoalGaugeView.legendValueText(value: 612, goal: 700) == "612/700")
        // NumberFormatter follows the current locale, so derive the
        // expected grouped values through the same shared formatter.
        #expect(
            GoalGaugeView.legendValueText(value: 8_432, goal: 10_000)
                == "\(NumberFormatters.integer(8_432))/\(NumberFormatters.integer(10_000))"
        )
    }

    @Test
    func legendValueTextKeepsTheGoalVisibleWithoutAValue() {
        #expect(GoalGaugeView.legendValueText(value: nil, goal: 700) == "—/700")
        #expect(GoalGaugeView.legendValueText(value: 612, goal: 0) == "—/0")
        #expect(GoalGaugeView.legendValueText(value: nil, goal: 0) == "—/0")
    }

    @Test
    func ringProgressIsZeroForNilValueOrNonPositiveGoal() {
        #expect(makeRing(value: nil, goal: 700).progress == 0)
        #expect(makeRing(value: 612, goal: 0).progress == 0)
        #expect(makeRing(value: 612, goal: -700).progress == 0)
        #expect(makeRing(value: -5, goal: 700).progress == 0)
    }

    @Test
    func ringProgressIsValueOverGoalClampedToOne() {
        #expect(makeRing(value: 612, goal: 700).progress == 612.0 / 700.0)
        #expect(makeRing(value: 8_432, goal: 10_000).progress == 0.8432)
        #expect(makeRing(value: 1_400, goal: 700).progress == 1)
    }

    @Test
    func ringsAreBuiltOuterFirstWithTheSharedAccents() {
        let rings = GoalGaugeView.rings(
            activeEnergy: 612,
            activeEnergyGoal: 700,
            steps: 8_432,
            stepsGoal: 10_000
        )
        #expect(rings.count == 2)
        // Outer ring first: active energy in the battery gold family.
        #expect(rings[0].label == String(localized: "Active energy"))
        #expect(rings[0].value == 612)
        #expect(rings[0].goal == 700)
        #expect(rings[0].unit == String(localized: "kcal"))
        #expect(sameColor(rings[0].color, VitalPalette.battery))
        #expect(sameColor(rings[0].labelColor, VitalPalette.batteryText))
        // Inner ring: steps in the energy green family.
        #expect(rings[1].label == String(localized: "Steps"))
        #expect(rings[1].value == 8_432)
        #expect(rings[1].goal == 10_000)
        #expect(rings[1].unit == String(localized: "steps"))
        #expect(sameColor(rings[1].color, VitalPalette.energy))
        #expect(sameColor(rings[1].labelColor, VitalPalette.energyText))
    }

    @Test
    func emptyStateRendersTheHairlineTracks() throws {
        let image = try #require(
            ImageRenderer(
                content: GoalGaugeView(activeEnergy: nil, activeEnergyGoal: 0, steps: nil, stepsGoal: 0)
            ).uiImage
        )
        #expect(image.size.width > 0)
        #expect(image.size.height > 0)
    }

    @Test
    func detailsBelowPlacesTheLegendRowsSideBySideUnderTheRings() throws {
        let beside = try #require(
            ImageRenderer(
                content: GoalGaugeView(
                    activeEnergy: 612,
                    activeEnergyGoal: 700,
                    steps: 8_432,
                    stepsGoal: 10_000
                )
            ).uiImage
        )
        let below = try #require(
            ImageRenderer(
                content: GoalGaugeView(
                    activeEnergy: 612,
                    activeEnergyGoal: 700,
                    steps: 8_432,
                    stepsGoal: 10_000,
                    detailsBelow: true
                )
            ).uiImage
        )
        let ringsOnly = try #require(
            ImageRenderer(
                content: GoalGaugeView(
                    activeEnergy: 612,
                    activeEnergyGoal: 700,
                    steps: 8_432,
                    stepsGoal: 10_000,
                    showsLegend: false
                )
            ).uiImage
        )
        // Rings-only mode is exactly the 118 pt gauge.
        #expect(ringsOnly.size.width == VitalLayout.gaugeSize)
        #expect(ringsOnly.size.height == VitalLayout.gaugeSize)
        // The legend renders beneath the rings...
        #expect(below.size.height > ringsOnly.size.height)
        // ...with the two rows side by side: the below layout ends up
        // wider than it is tall, and wider than the rings alone. With
        // the rows stacked vertically (the old arrangement) the narrow
        // legend column under the 118 pt rings would render taller than
        // wide instead, at exactly the rings-only width.
        #expect(below.size.width > below.size.height)
        #expect(below.size.width > ringsOnly.size.width)
        // The beside layout the widget faces keep stays wider than the
        // below layout and shorter than it.
        #expect(below.size.width < beside.size.width)
        #expect(below.size.height > beside.size.height)
    }

    @Test
    func geometryMatchesTheDocumentedConstants() {
        #expect(VitalLayout.gaugeSize == 118)
        #expect(VitalLayout.gaugeStroke == 10)
        #expect(VitalLayout.goalGaugeInnerStroke == 7)
        #expect(GoalGaugeView.innerRingSize < VitalLayout.gaugeSize - VitalLayout.gaugeStroke)
        // The HTML goal gauge geometry: the inner arc at radius 39.5 of
        // the 118 pt gauge, so with the half-stroke inset its visible
        // band stays 6 pt inside the outer band (radii 36-43 vs 49-59)
        // and the whole ring stays inside the frame.
        #expect(VitalLayout.goalGaugeInnerGap == 6)
        #expect(GoalGaugeView.innerRingSize == 86)
    }

    @Test
    func accessibilityValueAnnouncesBothGoals() {
        #expect(
            GoalGaugeView.accessibilityValue(
                activeEnergy: 612,
                activeEnergyGoal: 700,
                steps: 8432,
                stepsGoal: 10_000
            ).contains("612")
        )
        #expect(
            GoalGaugeView.accessibilityValue(
                activeEnergy: 612,
                activeEnergyGoal: 700,
                steps: 8432,
                stepsGoal: 10_000
            ).contains("700")
        )
        let value = GoalGaugeView.accessibilityValue(
            activeEnergy: 612,
            activeEnergyGoal: 700,
            steps: 8432,
            stepsGoal: 10_000
        )
        #expect(value.contains(NumberFormatters.integer(8432)))
        #expect(value.contains("700"))
        #expect(value.contains(NumberFormatters.integer(10_000)))
    }

    @Test
    func accessibilityValueUsesEmDashesForMissingValues() {
        let value = GoalGaugeView.accessibilityValue(
            activeEnergy: nil,
            activeEnergyGoal: 700,
            steps: nil,
            stepsGoal: 10_000
        )
        #expect(value.contains("—"))
    }

    @Test
    func activityGoalsMatchTheDesignConstants() {
        #expect(ActivityGoals.steps == 10_000)
        #expect(ActivityGoals.activeEnergyCalories == 700)
    }

    private func makeRing(value: Int?, goal: Int) -> GoalGaugeView.Ring {
        GoalGaugeView.Ring(
            label: "Active energy",
            value: value,
            goal: goal,
            unit: "kcal",
            color: .red,
            labelColor: .red
        )
    }

    /// Resolves a SwiftUI color to its UIKit components in the current
    /// appearance so two palette tokens can be compared.
    private func sameColor(_ lhs: Color, _ rhs: Color) -> Bool {
        components(of: lhs) == components(of: rhs)
    }

    private func components(of color: Color) -> (Double, Double, Double, Double) {
        let uiColor = UIColor(color)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return (red, green, blue, alpha)
    }
}
