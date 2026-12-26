import SwiftUI
import Testing
import UIKit
@testable import Domain
@testable import Presentation

/// Locks the sleep stage strip chart (AC-T3): an empty segment list
/// renders nothing, and the tap-hit fraction mapping returns the drawn
/// segment — its stage and its time range.
@MainActor
struct SleepStageStripViewTests {
    private let start = Date(timeIntervalSince1970: 1_772_000_000)

    private func segment(
        _ stage: SleepStageStripView.Stage,
        minutes: Double,
        from offset: Double = 0
    ) -> SleepStageStripView.Segment {
        SleepStageStripView.Segment(
            stage: stage,
            start: start.addingTimeInterval(offset * 60),
            end: start.addingTimeInterval((offset + minutes) * 60)
        )
    }

    // MARK: Empty input

    @Test
    func emptySegmentsAreNotRenderable() {
        #expect(!SleepStageStripView.isRenderable([]))
    }

    @Test
    func emptySegmentsRenderNothing() {
        let image = ImageRenderer(content: SleepStageStripView(segments: [])).uiImage
        #expect(image == nil)
    }

    // MARK: Tap-hit mapping

    @Test
    func hitMappingReturnsTheTappedSegmentStageAndRange() throws {
        let deep = segment(.deep, minutes: 60)
        let light = segment(.light, minutes: 60, from: 60)
        let rem = segment(.rem, minutes: 120, from: 120)
        let segments = [deep, light, rem]

        // The 4-hour session's half spans map to the segment covering
        // that time.
        let first = try #require(SleepStageStripView.hitSegment(atFraction: 0.1, in: segments))
        #expect(first.stage == .deep)
        #expect(first.start == deep.start)
        #expect(first.end == deep.end)

        let middle = try #require(SleepStageStripView.hitSegment(atFraction: 0.375, in: segments))
        #expect(middle.stage == .light)

        let last = try #require(SleepStageStripView.hitSegment(atFraction: 0.9, in: segments))
        #expect(last.stage == .rem)
        #expect(last.start == rem.start)
        #expect(last.end == rem.end)
    }

    @Test
    func hitMappingClampsOutOfRangeFractions() throws {
        let deep = segment(.deep, minutes: 60)
        let light = segment(.light, minutes: 60, from: 60)
        let segments = [deep, light]

        #expect(SleepStageStripView.hitSegment(atFraction: -0.5, in: segments)?.stage == .deep)
        #expect(SleepStageStripView.hitSegment(atFraction: 1.5, in: segments)?.stage == .light)
        #expect(SleepStageStripView.hitSegment(atFraction: 0.5, in: []) == nil)
    }

    // MARK: Quarter time ticks

    @Test
    func tickDatesLandAtStartQuartersAndEnd() {
        let start = Date(timeIntervalSince1970: 1_772_000_000)
        let span = 8.0 * 3_600
        let dates = SleepStageStripView.tickDates(from: start, to: start.addingTimeInterval(span))
        #expect(dates.count == 5)
        #expect(dates[0] == start)
        #expect(abs(dates[1].timeIntervalSince(start) - 0.25 * span) < 0.001)
        #expect(abs(dates[2].timeIntervalSince(start) - 0.5 * span) < 0.001)
        #expect(abs(dates[3].timeIntervalSince(start) - 0.75 * span) < 0.001)
        #expect(abs(dates[4].timeIntervalSince(start) - span) < 0.001)
    }

    @Test
    func tickDatesAreEmptyWithoutASpan() {
        #expect(SleepStageStripView.tickDates(from: nil, to: Date()).isEmpty)
        let start = Date(timeIntervalSince1970: 1_772_000_000)
        #expect(SleepStageStripView.tickDates(from: start, to: start).isEmpty)
    }

    // MARK: Domain mapping

    @Test
    func segmentsMapPersistedStageEvents() {
        let events = [
            MyDayStatsSnapshot.SleepStageEvent(
                startDate: start,
                endDate: start.addingTimeInterval(3600),
                stage: "deep"
            ),
            MyDayStatsSnapshot.SleepStageEvent(
                startDate: start.addingTimeInterval(3600),
                endDate: start.addingTimeInterval(7200),
                stage: "rem"
            ),
            MyDayStatsSnapshot.SleepStageEvent(
                startDate: start.addingTimeInterval(7200),
                endDate: start.addingTimeInterval(7260),
                stage: "banana"
            ),
            MyDayStatsSnapshot.SleepStageEvent(
                startDate: start.addingTimeInterval(7260),
                endDate: start.addingTimeInterval(7200),
                stage: "light"
            ),
        ]
        let segments = SleepStageStripView.segments(from: events)
        #expect(segments.count == 2)
        #expect(segments[0].stage == .deep)
        #expect(segments[1].stage == .rem)
    }

    @Test
    func stageColorsComeFromTheVitalPalette() throws {
        for (stage, paletteColor) in [
            (SleepStageStripView.Stage.awake, VitalPalette.awake),
            (SleepStageStripView.Stage.light, VitalPalette.sleepLight),
            (SleepStageStripView.Stage.rem, VitalPalette.sleepRem),
            (SleepStageStripView.Stage.deep, VitalPalette.sleepDeep),
        ] {
            let stageComponents = try #require(rgba(stage.color))
            let paletteComponents = try #require(rgba(paletteColor))
            #expect(stageComponents == paletteComponents)
        }
    }

    // MARK: Helpers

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
        guard uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        return (Double(red), Double(green), Double(blue))
    }
}
