import SwiftUI
import Testing
import UIKit
@testable import Domain
@testable import Presentation

/// Locks the merged goal gauge (AC-T6, AC-T3): both arcs clamp their
/// trim fractions to 0...1, a nil value or a zero goal renders empty
/// hairline tracks with an em-dash value (never a fabricated percent),
/// the geometry matches the documented `VitalLayout` constants shared
/// with `GaugeRingView` (118 pt, outer stroke 10, inner stroke 7), and
/// the gauge collapses into one VoiceOver element announcing both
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
    func nilValueOrZeroGoalDisplaysAnEmDash() {
        #expect(GoalGaugeView.displayedValue(activeEnergy: nil, activeEnergyGoal: 700) == "—")
        #expect(GoalGaugeView.displayedValue(activeEnergy: 612, activeEnergyGoal: 0) == "—")
        #expect(GoalGaugeView.displayedValue(activeEnergy: 612, activeEnergyGoal: 700) == "612")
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
}
