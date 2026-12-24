import Foundation
import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct SleepStagesChartTests {
    private let nightStart = Date(timeIntervalSince1970: 1_772_000_000)

    private var nightEnd: Date { nightStart.addingTimeInterval(8 * 3_600) }

    // MARK: - Fillets

    @Test
    func filletRadiusClampsToMaxRadiusWhenSpaceAllows() {
        let segment = makeSegment(stage: "rem", level: 2, start: nightStart, duration: 3_600)
        let neighbor = makeSegment(stage: "light", level: 1, start: nightStart, duration: 3_600)

        let fillet = SleepStagesChart.fillet(
            date: nightStart,
            horizontal: 1,
            segment: segment,
            neighbor: neighbor,
            opposite: nil,
            width: 200,
            connectorWidth: 10.0 / 3.0,
            maxRadius: 4
        )

        #expect(fillet?.radius == 4)
        #expect(fillet?.vertical == 1)
    }

    @Test
    func filletRadiusClampsToAvailableSpace() {
        let segment = makeSegment(stage: "rem", level: 2, start: nightStart, duration: 3_600)
        let neighbor = makeSegment(stage: "light", level: 1, start: nightStart, duration: 3_600)
        let width: CGFloat = 5
        let connectorWidth: CGFloat = 10.0 / 3.0

        let fillet = SleepStagesChart.fillet(
            date: nightStart,
            horizontal: 1,
            segment: segment,
            neighbor: neighbor,
            opposite: nil,
            width: width,
            connectorWidth: connectorWidth,
            maxRadius: 4
        )

        #expect(fillet?.radius == min(4, (width - connectorWidth) / 1))
    }

    @Test
    func filletIsSkippedWhenSegmentNarrowerThanConnector() {
        let segment = makeSegment(stage: "rem", level: 2, start: nightStart, duration: 3_600)
        let neighbor = makeSegment(stage: "light", level: 1, start: nightStart, duration: 3_600)

        let fillet = SleepStagesChart.fillet(
            date: nightStart,
            horizontal: 1,
            segment: segment,
            neighbor: neighbor,
            opposite: nil,
            width: 2,
            connectorWidth: 10.0 / 3.0,
            maxRadius: 4
        )

        #expect(fillet == nil)
    }

    @Test
    func filletIsSkippedWhenAvailableSpaceIsBelowMinimum() {
        let segment = makeSegment(stage: "rem", level: 2, start: nightStart, duration: 3_600)
        let neighbor = makeSegment(stage: "light", level: 1, start: nightStart, duration: 3_600)

        // Available space 0.2 pt is below the 0.3 pt minimum.
        let fillet = SleepStagesChart.fillet(
            date: nightStart,
            horizontal: 1,
            segment: segment,
            neighbor: neighbor,
            opposite: nil,
            width: 10.0 / 3.0 + 0.2,
            connectorWidth: 10.0 / 3.0,
            maxRadius: 4
        )

        #expect(fillet == nil)
    }

    @Test
    func filletSharingEdgeHalvesAvailableSpace() {
        let segment = makeSegment(stage: "rem", level: 2, start: nightStart, duration: 3_600)
        let neighbor = makeSegment(stage: "light", level: 1, start: nightStart, duration: 3_600)
        // The opposite neighbor is also below the segment, so both connectors
        // leave the same edge and share the free space.
        let opposite = makeSegment(stage: "deep", level: 0, start: nightStart, duration: 3_600)

        let shared = SleepStagesChart.fillet(
            date: nightStart,
            horizontal: 1,
            segment: segment,
            neighbor: neighbor,
            opposite: opposite,
            width: 10,
            connectorWidth: 4,
            maxRadius: 4
        )
        let unshared = SleepStagesChart.fillet(
            date: nightStart,
            horizontal: 1,
            segment: segment,
            neighbor: neighbor,
            opposite: nil,
            width: 10,
            connectorWidth: 4,
            maxRadius: 4
        )

        // (10 - 4) / 2 = 3 when sharing, min(4, 10 - 4) = 4 otherwise.
        #expect(shared?.radius == 3)
        #expect(unshared?.radius == 4)
    }

    @Test
    func filletVerticalDirectionFollowsLevelComparison() {
        let upper = makeSegment(stage: "rem", level: 2, start: nightStart, duration: 3_600)
        let lower = makeSegment(stage: "light", level: 1, start: nightStart, duration: 3_600)

        let upward = SleepStagesChart.fillet(
            date: nightStart,
            horizontal: 1,
            segment: upper,
            neighbor: lower,
            opposite: nil,
            width: 200,
            connectorWidth: 4,
            maxRadius: 4
        )
        let downward = SleepStagesChart.fillet(
            date: nightStart,
            horizontal: 1,
            segment: lower,
            neighbor: upper,
            opposite: nil,
            width: 200,
            connectorWidth: 4,
            maxRadius: 4
        )

        #expect(upward?.vertical == 1)
        #expect(downward?.vertical == -1)
    }

    // MARK: - Fillet contiguity

    @Test
    func filletsSkipGappedBoundaries() {
        // A 600 s time gap between the two segments: no contiguous boundary.
        let segments = [
            makeSegment(stage: "rem", level: 2, start: nightStart, duration: 3_600),
            makeSegment(
                stage: "light",
                level: 1,
                start: nightStart.addingTimeInterval(4_200),
                duration: 3_600
            ),
        ]

        let fillets = SleepStagesChart.fillets(
            for: segments,
            plotWidth: 400,
            visibleDuration: 8 * 3_600,
            connectorWidth: 10.0 / 3.0,
            maxRadius: 4
        )

        #expect(fillets.isEmpty)
    }

    @Test
    func filletsOnlyAtContiguousBoundaries() {
        // The first pair touches; the second pair has a 600 s gap.
        let segments = [
            makeSegment(stage: "rem", level: 2, start: nightStart, duration: 1_800),
            makeSegment(stage: "light", level: 1, start: nightStart.addingTimeInterval(1_800), duration: 1_800),
            makeSegment(stage: "deep", level: 0, start: nightStart.addingTimeInterval(4_200), duration: 1_800),
        ]

        let fillets = SleepStagesChart.fillets(
            for: segments,
            plotWidth: 400,
            visibleDuration: 8 * 3_600,
            connectorWidth: 10.0 / 3.0,
            maxRadius: 4
        )

        // The contiguous pair yields one fillet per segment at the shared
        // boundary; the gapped pair yields none.
        #expect(fillets.count == 2)
        #expect(fillets.allSatisfy { $0.date == nightStart.addingTimeInterval(1_800) })
        #expect(fillets.map(\.horizontal).sorted() == [-1, 1])
    }

    // MARK: - Transition contiguity

    @Test
    func transitionsSkipGappedBoundaries() {
        // A 600 s time gap between the two segments: no contiguous boundary.
        let segments = [
            makeSegment(stage: "rem", level: 2, start: nightStart, duration: 3_600),
            makeSegment(
                stage: "light",
                level: 1,
                start: nightStart.addingTimeInterval(4_200),
                duration: 3_600
            ),
        ]

        let transitions = SleepStagesChart.transitions(for: segments)

        #expect(transitions.isEmpty)
    }

    @Test
    func transitionsOnlyAtContiguousBoundaries() {
        // The first pair touches; the second pair has a 600 s gap.
        let segments = [
            makeSegment(stage: "rem", level: 2, start: nightStart, duration: 1_800),
            makeSegment(stage: "light", level: 1, start: nightStart.addingTimeInterval(1_800), duration: 1_800),
            makeSegment(stage: "deep", level: 0, start: nightStart.addingTimeInterval(4_200), duration: 1_800),
        ]

        let transitions = SleepStagesChart.transitions(for: segments)

        // Only the contiguous pair yields a connector, at the shared boundary.
        #expect(transitions.count == 1)
        #expect(transitions[0].date == nightStart.addingTimeInterval(1_800))
    }

    // MARK: - Drag direction

    @Test
    func dominantlyHorizontalDragScrollsTheChart() {
        #expect(SleepStagesChart.isHorizontalDrag(translation: CGSize(width: 12, height: 3)))
        #expect(SleepStagesChart.isHorizontalDrag(translation: CGSize(width: -12, height: 3)))
    }

    @Test
    func dominantlyVerticalDragBelongsToThePage() {
        #expect(!SleepStagesChart.isHorizontalDrag(translation: CGSize(width: 3, height: 12)))
        #expect(!SleepStagesChart.isHorizontalDrag(translation: CGSize(width: 0, height: 12)))
    }

    @Test
    func balancedOrZeroDragIsNotHorizontal() {
        #expect(!SleepStagesChart.isHorizontalDrag(translation: CGSize(width: 5, height: 5)))
        #expect(!SleepStagesChart.isHorizontalDrag(translation: .zero))
    }

    // MARK: - Border gradient

    @Test
    func gradientColorMixesBetweenBracketingStops() {
        let gradient = BorderGradient(stops: [(10, RGB(0x000000)), (0, RGB(0xFFFFFF))])

        // Halfway between the stops: a linear RGB mix, not a flat color.
        let mixed = gradient.color(at: 5)
        #expect(mixed.red == 0.5)
        #expect(mixed.green == 0.5)
        #expect(mixed.blue == 0.5)
    }

    @Test
    func gradientColorClampsOutsideTheStops() {
        let gradient = BorderGradient(stops: [(10, RGB(0x000000)), (0, RGB(0xFFFFFF))])

        #expect(gradient.color(at: 12) == RGB(0x000000))
        #expect(gradient.color(at: -5) == RGB(0xFFFFFF))
    }

    @Test
    func gradientStopsSliceIntoTheMarkSlice() {
        let gradient = BorderGradient(
            stops: [(10, RGB(0x000000)), (5, RGB(0xFF0000)), (0, RGB(0xFFFFFF))]
        )

        let stops = gradient.gradientStops(from: 8, to: 2)

        // Endpoints plus the one stop strictly inside the slice.
        #expect(stops.count == 3)
        #expect(stops[0].location == 0)
        #expect(stops[1].location == 0.5)
        #expect(stops[2].location == 1)
    }

    @Test
    func darkCoreBorderStopsMatchHealthValues() {
        let stops = SleepStagesChartPalette.darkBorderStops["light"]

        #expect(stops?.count == 4)
        #expect(stops?[0].location == 0)
        #expect(stops?[0].color == RGB(0x0F4B81))
        #expect(stops?[1].location == 0.52)
        #expect(stops?[1].color == RGB(0x064280))
        #expect(stops?[2].location == 0.79)
        #expect(stops?[2].color == RGB(0x0A3B77))
        #expect(stops?[3].location == 1)
        #expect(stops?[3].color == RGB(0x0C336C))
    }

    // MARK: - Grid

    @Test
    func gridStrideLadderByVisibleDuration() {
        #expect(SleepStagesChart.gridStride(forDuration: 5 * 3_600) == 120)
        #expect(SleepStagesChart.gridStride(forDuration: 4 * 3_600) == 120)
        #expect(SleepStagesChart.gridStride(forDuration: 3 * 3_600) == 60)
        #expect(SleepStagesChart.gridStride(forDuration: 2 * 3_600) == 60)
        #expect(SleepStagesChart.gridStride(forDuration: 90 * 60) == 30)
        #expect(SleepStagesChart.gridStride(forDuration: 3_600) == 30)
        #expect(SleepStagesChart.gridStride(forDuration: 59 * 60) == 15)
        #expect(SleepStagesChart.gridStride(forDuration: 20 * 60) == 15)
    }

    @Test
    func gridDatesAlignToStrideAndExcludeNightEdges() {
        let domain = nightStart...nightEnd

        let dates = SleepStagesChart.gridDates(in: domain, domain: domain, strideMinutes: 120)

        // 8 h visible at a 120 min stride: ticks at 2 h, 4 h and 6 h offsets,
        // the night edges themselves are excluded.
        #expect(dates.count == 3)
        #expect(dates.allSatisfy { $0 != domain.lowerBound && $0 != domain.upperBound })
        #expect(
            dates.allSatisfy {
                $0.timeIntervalSince(domain.lowerBound).truncatingRemainder(dividingBy: 7_200) == 0
            }
        )
    }

    @Test
    func gridDatesAlignToStrideWhenZoomed() {
        let domain = nightStart...nightEnd
        let range = nightStart.addingTimeInterval(3_600)...nightStart.addingTimeInterval(9_000)

        let dates = SleepStagesChart.gridDates(in: range, domain: domain, strideMinutes: 120)

        // The first tick at or after the visible lower bound, aligned to the
        // night start: one hour offset rounds up to the 2 h tick.
        #expect(dates == [nightStart.addingTimeInterval(7_200)])
    }

    // MARK: - Range math

    @Test
    func clampedKeepsRangeInsideDomain() {
        let domain = nightStart...nightEnd
        let inside = nightStart.addingTimeInterval(7_200)...nightStart.addingTimeInterval(14_400)

        #expect(SleepStagesChart.clamped(inside, to: domain) == inside)
    }

    @Test
    func clampedKeepsDurationWhenRangeEscapesAboveDomain() {
        let domain = nightStart...nightEnd
        let beyond = nightStart.addingTimeInterval(25_200)...nightStart.addingTimeInterval(32_400)

        let clamped = SleepStagesChart.clamped(beyond, to: domain)

        #expect(clamped.upperBound == domain.upperBound)
        #expect(clamped.lowerBound == domain.upperBound.addingTimeInterval(-7_200))
    }

    @Test
    func clampedStopsAtDomainLowerBoundWhenDraggingPastNightStart() {
        let domain = nightStart...nightEnd
        let visible = nightStart.addingTimeInterval(3_600)...nightStart.addingTimeInterval(10_800)
        let dragged = SleepStagesChart.shifted(visible, by: -5 * 3_600)

        let clamped = SleepStagesChart.clamped(dragged, to: domain)

        #expect(clamped.lowerBound == domain.lowerBound)
        #expect(clamped.upperBound == domain.lowerBound.addingTimeInterval(7_200))
    }

    @Test
    func shiftedMovesRangeByInterval() {
        let range = nightStart...nightStart.addingTimeInterval(3_600)

        let shifted = SleepStagesChart.shifted(range, by: 1_800)

        #expect(shifted.lowerBound == nightStart.addingTimeInterval(1_800))
        #expect(shifted.upperBound == nightStart.addingTimeInterval(5_400))
    }

    @Test
    func interpolatedMovesBoundsByFraction() {
        let start = nightStart...nightStart.addingTimeInterval(3_600)
        let end = nightStart.addingTimeInterval(7_200)...nightStart.addingTimeInterval(10_800)

        let mid = SleepStagesChart.interpolated(from: start, to: end, by: 0.5)

        #expect(mid.lowerBound == nightStart.addingTimeInterval(3_600))
        #expect(mid.upperBound == nightStart.addingTimeInterval(7_200))
    }

    // MARK: - Stage descriptor

    @Test
    func descriptorLevelsMatchHypnogramOrder() {
        #expect(SleepStageDescriptor.deep.level == 0)
        #expect(SleepStageDescriptor.light.level == 1)
        #expect(SleepStageDescriptor.rem.level == 2)
        #expect(SleepStageDescriptor.awake.level == 3)
        #expect(SleepStageDescriptor.descriptor(for: "light") == .light)
        #expect(SleepStageDescriptor.descriptor(for: "unknown") == nil)
    }

    private func makeSegment(
        stage: String,
        level: Double,
        start: Date,
        duration: TimeInterval
    ) -> StageSegment {
        StageSegment(
            event: MyDayStatsSnapshot.SleepStageEvent(
                startDate: start,
                endDate: start.addingTimeInterval(duration),
                stage: stage
            ),
            level: level
        )
    }
}
