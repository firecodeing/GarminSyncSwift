import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Domain
@testable import Presentation

/// Locks the VoiceOver summary strings every Vital chart shares
/// (AC-A1 foundation): min/average/max formatting from the same series
/// the chart draws, and an em dash when the series is empty — the
/// audible chart always matches the drawn one.
struct ChartAccessibilityTests {
    @Test
    func seriesSummaryFormatsMinAverageMax() {
        let summary = ChartAccessibility.seriesSummary([55, 48, 62, 71, 74], unit: "bpm")
        #expect(summary == "min 48, average 62, max 74 bpm")
    }

    @Test
    func seriesSummaryKeepsFractionalAverages() {
        let summary = ChartAccessibility.seriesSummary([40, 41], unit: "ms")
        #expect(summary == "min 40, average \(NumberFormatters.decimal1(40.5)), max 41 ms")
    }

    @Test
    func seriesSummaryUsesEmDashOnEmptySeries() {
        #expect(ChartAccessibility.seriesSummary([], unit: "bpm") == "—")
    }

    @Test
    func chartValuePrefixesTheMetricTitle() {
        let value = ChartAccessibility.chartValue(
            title: "Heart Rate",
            values: [55, 48, 62, 71, 74],
            unit: "bpm"
        )
        #expect(value == "Heart Rate: min 48, average 62, max 74 bpm")
    }

    @Test
    func chartValueUsesEmDashOnEmptySeries() {
        #expect(ChartAccessibility.chartValue(title: "Stress", values: [], unit: "%") == "—")
    }

    @Test
    func stageBarsValueSumsPerStageDurations() {
        let session = MyDayStatsSnapshot.SleepSession(
            startDate: Date(timeIntervalSince1970: 1_772_000_000),
            endDate: nil,
            deepDuration: 3600,
            lightDuration: 7200,
            remDuration: 4500,
            awakeDuration: 600,
            overallScore: nil
        )
        let value = ChartAccessibility.stageBarsValue(sessions: [session])
        #expect(value == "deep 1 hr 0 min, light 2 hr 0 min, REM 1 hr 15 min, awake 10 min")
    }

    @Test
    func stageBarsValueUsesEmDashOnEmptySessions() {
        #expect(ChartAccessibility.stageBarsValue(sessions: []) == "—")
    }

    @Test
    func stageStripValueReportsTotalAndPerStageDurations() {
        let start = Date(timeIntervalSince1970: 1_772_000_000)
        var cursor = start
        var segments: [SleepStageStripView.Segment] = []
        for (stage, minutes) in [(SleepStageStripView.Stage.deep, 96), (.light, 192), (.rem, 114), (.awake, 21)] {
            let end = cursor.addingTimeInterval(Double(minutes) * 60)
            segments.append(
                SleepStageStripView.Segment(stage: stage, start: cursor, end: end)
            )
            cursor = end
        }
        let value = ChartAccessibility.stageStripValue(segments: segments)
        // Total asleep excludes the awake segment: 402 minutes.
        #expect(value == "Asleep 6 hr 42 min; Awake 21 min; Light 3 hr 12 min; REM 1 hr 54 min; Deep 1 hr 36 min")
    }

    @Test
    func stageStripValueUsesEmDashOnEmptySegments() {
        #expect(ChartAccessibility.stageStripValue(segments: []) == "—")
    }

    // MARK: Heart-rate zone mapping

    @Test
    func zoneBoundariesMapToTheCorrectName() {
        // The HTML `zoneFor` mapping: Low < 80, Moderate 80-99,
        // Elevated 100-129, High >= 130.
        #expect(HeartRateZoneMapper.name(forBpm: 79) == String(localized: "Low"))
        #expect(HeartRateZoneMapper.name(forBpm: 80) == String(localized: "Moderate"))
        #expect(HeartRateZoneMapper.name(forBpm: 99) == String(localized: "Moderate"))
        #expect(HeartRateZoneMapper.name(forBpm: 100) == String(localized: "Elevated"))
        #expect(HeartRateZoneMapper.name(forBpm: 129) == String(localized: "Elevated"))
        #expect(HeartRateZoneMapper.name(forBpm: 130) == String(localized: "High"))
        #expect(HeartRateZoneMapper.name(forBpm: 131) == String(localized: "High"))
    }

    @Test
    func zoneBoundariesMapToTheCorrectBandColor() throws {
        let blue = try #require(rgba(VitalPalette.stressBand1))
        let green = try #require(rgba(VitalPalette.stressBand2))
        let yellow = try #require(rgba(VitalPalette.stressBand3))
        let red = try #require(rgba(VitalPalette.stressBand4))
        let lowColor = try #require(rgba(HeartRateZoneMapper.color(forBpm: 79)))
        let moderateColor = try #require(rgba(HeartRateZoneMapper.color(forBpm: 80)))
        let moderateUpperColor = try #require(rgba(HeartRateZoneMapper.color(forBpm: 99)))
        let elevatedColor = try #require(rgba(HeartRateZoneMapper.color(forBpm: 100)))
        let elevatedUpperColor = try #require(rgba(HeartRateZoneMapper.color(forBpm: 129)))
        let highColor = try #require(rgba(HeartRateZoneMapper.color(forBpm: 130)))
        let highUpperColor = try #require(rgba(HeartRateZoneMapper.color(forBpm: 131)))
        #expect(lowColor == blue)
        #expect(moderateColor == green)
        #expect(moderateUpperColor == green)
        #expect(elevatedColor == yellow)
        #expect(elevatedUpperColor == yellow)
        #expect(highColor == red)
        #expect(highUpperColor == red)
    }

    @Test
    func extremeAnnotationsTakeTheirZoneColor() throws {
        // A day-minimum dot at 48 bpm is blue (low zone); a day-peak dot
        // at 142 bpm is red (high zone).
        let lowZone = try #require(rgba(HeartRateZoneMapper.color(forBpm: 48)))
        let highZone = try #require(rgba(HeartRateZoneMapper.color(forBpm: 142)))
        let band1 = try #require(rgba(VitalPalette.stressBand1))
        let band4 = try #require(rgba(VitalPalette.stressBand4))
        #expect(lowZone == band1)
        #expect(highZone == band4)
    }

    /// Resolves a dynamic color to its light-mode sRGB components; nil
    /// when the color fails to resolve.
    private func rgba(_ color: Color) -> (red: Double, green: Double, blue: Double)? {
        let uiColor = UIColor(color).resolvedColor(
            with: UITraitCollection(userInterfaceStyle: .light)
        )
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
