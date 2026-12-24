import SwiftUI
import Testing
import UIKit
@testable import Domain
@testable import Presentation

/// Locks the sleep stage strip micro-chart (AC-T3): an empty segment
/// list renders nothing, segment proportions always sum to the strip
/// width (gaps included), and the tap-hit mapping returns the drawn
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

    @Test
    func layoutOfEmptySegmentsIsEmpty() {
        #expect(SleepStageStripView.layout(segments: [], width: 300).isEmpty)
    }

    // MARK: Proportions

    @Test
    func segmentWidthsPlusGapsSumToStripWidth() throws {
        let segments = [
            segment(.deep, minutes: 60),
            segment(.light, minutes: 60, from: 60),
            segment(.rem, minutes: 120, from: 120),
        ]
        let width: CGFloat = 300
        let frames = SleepStageStripView.layout(segments: segments, width: width)
        #expect(frames.count == 3)
        let gap = SleepStageStripView.segmentGap
        let total = frames.map(\.frame.width).reduce(0, +) + gap * CGFloat(frames.count - 1)
        #expect(abs(total - width) < 0.001)
    }

    @Test
    func segmentWidthsAreProportionalToDurations() throws {
        let segments = [
            segment(.deep, minutes: 60),
            segment(.light, minutes: 60, from: 60),
            segment(.rem, minutes: 120, from: 120),
        ]
        let frames = SleepStageStripView.layout(segments: segments, width: 300)
        #expect(frames.count == 3)
        // Usable width 296 split by 1:1:2 durations: 74, 74, 148.
        #expect(abs(frames[0].frame.width - 74) < 0.001)
        #expect(abs(frames[1].frame.width - 74) < 0.001)
        #expect(abs(frames[2].frame.width - 148) < 0.001)
    }

    @Test
    func singleSegmentFillsTheWholeStrip() throws {
        let frames = SleepStageStripView.layout(segments: [segment(.deep, minutes: 480)], width: 300)
        #expect(frames.count == 1)
        #expect(abs(frames[0].frame.width - 300) < 0.001)
    }

    // MARK: Tap-hit mapping

    @Test
    func hitMappingReturnsTheTappedSegmentStageAndRange() throws {
        let deep = segment(.deep, minutes: 60)
        let light = segment(.light, minutes: 60, from: 60)
        let rem = segment(.rem, minutes: 120, from: 120)
        let frames = SleepStageStripView.layout(segments: [deep, light, rem], width: 300)
        #expect(frames.count == 3)

        let first = try #require(SleepStageStripView.hitSegment(atX: 10, in: frames))
        #expect(first.stage == .deep)
        #expect(first.start == deep.start)
        #expect(first.end == deep.end)

        let last = try #require(SleepStageStripView.hitSegment(atX: 290, in: frames))
        #expect(last.stage == .rem)
        #expect(last.start == rem.start)
        #expect(last.end == rem.end)
    }

    @Test
    func hitMappingSkipsGapPositions() throws {
        let deep = segment(.deep, minutes: 60)
        let light = segment(.light, minutes: 60, from: 60)
        let frames = SleepStageStripView.layout(segments: [deep, light], width: 300)
        #expect(frames.count == 2)
        let gapX = frames[0].frame.maxX + 1
        #expect(SleepStageStripView.hitSegment(atX: gapX, in: frames) == nil)
    }

    // MARK: HTML corner radii

    @Test
    func endCapSegmentsUseTheConstantCapRadius() {
        // The first and last segments get the 4 pt end-cap radius
        // regardless of the strip height (the HTML `stageTimeline`
        // constants, not height-derived values).
        let first = SleepStageStripView.cornerRadii(index: 0, count: 3)
        #expect(first.topLeading == SleepStageStripView.endCapRadius)
        #expect(first.bottomLeading == SleepStageStripView.endCapRadius)
        #expect(first.topTrailing == SleepStageStripView.innerSegmentRadius)
        #expect(first.bottomTrailing == SleepStageStripView.innerSegmentRadius)

        let last = SleepStageStripView.cornerRadii(index: 2, count: 3)
        #expect(last.topTrailing == SleepStageStripView.endCapRadius)
        #expect(last.bottomTrailing == SleepStageStripView.endCapRadius)
        #expect(last.topLeading == SleepStageStripView.innerSegmentRadius)
        #expect(last.bottomLeading == SleepStageStripView.innerSegmentRadius)

        let single = SleepStageStripView.cornerRadii(index: 0, count: 1)
        #expect(single.topLeading == SleepStageStripView.endCapRadius)
        #expect(single.bottomTrailing == SleepStageStripView.endCapRadius)
    }

    @Test
    func innerSegmentsUseTheConstantInnerRadius() {
        let inner = SleepStageStripView.cornerRadii(index: 1, count: 3)
        #expect(inner.topLeading == SleepStageStripView.innerSegmentRadius)
        #expect(inner.bottomLeading == SleepStageStripView.innerSegmentRadius)
        #expect(inner.topTrailing == SleepStageStripView.innerSegmentRadius)
        #expect(inner.bottomTrailing == SleepStageStripView.innerSegmentRadius)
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
