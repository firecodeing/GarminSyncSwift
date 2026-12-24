import SwiftUI
import Testing
import UIKit
@testable import Domain
@testable import Presentation

/// Locks the HRV balance gauge's zone and marker mapping (AC-R1e
/// foundation, AC-T3): a value below the balanced range lands in the
/// red zone, within it in the green zone, above it in the yellow zone;
/// the marker position is proportional on the derived scale
/// (`balancedLower − margin` … `balancedUpper + margin`, `margin =
/// max(5 ms, 20 % of the band width)`) and clamps at the scale edges; a
/// nil baseline yields no band; the zone colors resolve from the
/// stress band token family in both appearances.
@MainActor
struct HrvBalanceGaugeTests {
    private let baseline = (lower: 45.0, upper: 51.0)

    // MARK: Baseline input

    @Test
    func nilBaselineYieldsNoGaugeInput() {
        #expect(HrvBalanceGauge.baseline(from: nil) == nil)
        let partial = MyDayStatsSnapshot.HrvSummary(
            baselineBalancedLower: nil,
            baselineBalancedUpper: 51
        )
        #expect(HrvBalanceGauge.baseline(from: partial) == nil)
    }

    @Test
    func validBaselineMapsThrough() {
        let summary = MyDayStatsSnapshot.HrvSummary(
            baselineBalancedLower: 45,
            baselineBalancedUpper: 51
        )
        let mapped = HrvBalanceGauge.baseline(from: summary)
        #expect(mapped?.lower == 45)
        #expect(mapped?.upper == 51)
    }

    // MARK: Scale rule

    @Test
    func marginIsFiveMsOrTwentyPercentOfTheBandWidth() {
        // Band width 6 ms: 20 % is 1.2 ms, so the 5 ms floor applies.
        #expect(HrvBalanceGauge.margin(baseline: baseline) == 5)
        // Band width 50 ms: 20 % is 10 ms, above the floor.
        #expect(HrvBalanceGauge.margin(baseline: (lower: 40, upper: 90)) == 10)
    }

    @Test
    func scaleAddsTheMarginOnBothSides() {
        let scale = HrvBalanceGauge.scale(baseline: baseline)
        #expect(scale.lowerBound == 40)
        #expect(scale.upperBound == 56)
    }

    // MARK: Zone mapping

    @Test
    func valuesBelowTheRangeLandInTheRedZone() {
        #expect(HrvBalanceGauge.Zone.containing(38, baseline: baseline) == .below)
        #expect(HrvBalanceGauge.Zone.containing(44.9, baseline: baseline) == .below)
    }

    @Test
    func valuesInsideTheRangeLandInTheGreenZone() {
        #expect(HrvBalanceGauge.Zone.containing(45, baseline: baseline) == .balanced)
        #expect(HrvBalanceGauge.Zone.containing(48, baseline: baseline) == .balanced)
        #expect(HrvBalanceGauge.Zone.containing(51, baseline: baseline) == .balanced)
    }

    @Test
    func valuesAboveTheRangeLandInTheYellowZone() {
        #expect(HrvBalanceGauge.Zone.containing(51.1, baseline: baseline) == .above)
        #expect(HrvBalanceGauge.Zone.containing(60, baseline: baseline) == .above)
    }

    @Test
    func zoneColorsComeFromTheStressBandTokens() throws {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let below = try #require(rgba(HrvBalanceGauge.Zone.below.color, style: style))
            let balanced = try #require(rgba(HrvBalanceGauge.Zone.balanced.color, style: style))
            let above = try #require(rgba(HrvBalanceGauge.Zone.above.color, style: style))
            let band4 = try #require(rgba(VitalPalette.stressBand4, style: style))
            let band2 = try #require(rgba(VitalPalette.stressBand2, style: style))
            let band3 = try #require(rgba(VitalPalette.stressBand3, style: style))
            #expect(below == band4)
            #expect(balanced == band2)
            #expect(above == band3)
        }
    }

    // MARK: Marker position

    @Test
    func markerPositionIsProportionalOnTheScale() {
        // Scale 40...56: the middle of the balanced range (48) sits at
        // the middle of the band.
        let middle = HrvBalanceGauge.markerFraction(value: 48, baseline: baseline)
        #expect(abs(middle - 0.5) < 0.001)
        // The scale's lower edge maps to 0.
        #expect(HrvBalanceGauge.markerFraction(value: 40, baseline: baseline) == 0)
        // The scale's upper edge maps to 1.
        #expect(HrvBalanceGauge.markerFraction(value: 56, baseline: baseline) == 1)
    }

    @Test
    func markerClampsAtTheScaleEdges() {
        #expect(HrvBalanceGauge.markerFraction(value: 20, baseline: baseline) == 0)
        #expect(HrvBalanceGauge.markerFraction(value: 99, baseline: baseline) == 1)
    }

    // MARK: Helpers

    private func rgba(_ color: Color, style: UIUserInterfaceStyle) -> (Double, Double, Double)? {
        let uiColor = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return nil
        }
        return (Double(red), Double(green), Double(blue))
    }
}
