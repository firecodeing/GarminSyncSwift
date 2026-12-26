import Foundation
import SwiftUI
import Testing
@testable import Domain
@testable import Presentation

/// Locks the multi-day `TrendLineChart` axis derivation, selection
/// mapping and window paging (AC-D12/AC-D13 capability, AC-A2): the 3
/// y-gridline values derive from the series' min/max, the 5 x-axis
/// label dates land at the start, quarter marks and end of the range,
/// the selection x-mapping accounts for the left plot inset, the paging
/// arithmetic steps the 30-day window and clamps at today and at the
/// oldest persisted sample, and the window label reads "Last 30 days"
/// for the most recent window and a range label for earlier windows.
@MainActor
struct TrendLineChartTests {
    private let start = Date(timeIntervalSince1970: 1_772_000_000)
    private var today: Date { start }
    private var day: TimeInterval { 24 * 60 * 60 }

    // MARK: Axis derivation

    @Test
    func yGridlinesDeriveFromTheSeriesMinMax() {
        let gridlines = TrendLineChart.yGridlineValues(min: 42, max: 62)
        #expect(gridlines.count == 3)
        #expect(gridlines[0] == 42)
        #expect(abs(gridlines[1] - 52) < 0.001)
        #expect(gridlines[2] == 62)
    }

    @Test
    func yGridlinesAreEmptyWithoutData() {
        #expect(TrendLineChart.yGridlineValues(min: nil, max: nil).isEmpty)
    }

    @Test
    func multiDayDomainExpandsByOneUnitAroundTheSeriesMinMax() {
        // The HTML `#hr-trend` domain: min = data.min - 1,
        // max = data.max + 1.
        let domain = TrendLineChart.expandedDomain(min: 42, max: 62)
        #expect(domain?.lowerBound == 41)
        #expect(domain?.upperBound == 63)
        #expect(TrendLineChart.expandedDomain(min: nil, max: nil) == nil)
    }

    @Test
    func xLabelsLandAtStartQuarterMarksAndEnd() {
        let dates = TrendLineChart.xLabelDates(from: start, to: start.addingTimeInterval(4 * day))
        #expect(dates.count == 5)
        #expect(dates[0] == start)
        #expect(abs(dates[1].timeIntervalSince(start) - day) < 1)
        #expect(abs(dates[2].timeIntervalSince(start) - 2 * day) < 1)
        #expect(abs(dates[3].timeIntervalSince(start) - 3 * day) < 1)
        #expect(abs(dates[4].timeIntervalSince(start) - 4 * day) < 1)
    }

    @Test
    func xLabelsAreEmptyWithoutARange() {
        #expect(TrendLineChart.xLabelDates(from: nil, to: start).isEmpty)
    }

    // MARK: Selection mapping with the axis inset

    @Test
    func selectionMappingAccountsForTheAxisInset() throws {
        let frame = CGRect(x: 0, y: 0, width: 300, height: 120)
        let inset: CGFloat = TrendLineChart.yAxisInset
        let count = 31
        // A touch at the plot-space position x with the inset maps to
        // the same point the zero-inset mapping returns for the same
        // plot position.
        let withInset = try #require(
            ChartSelectionOverlay.selectedIndex(atX: 100 + inset, frame: frame, inset: inset, count: count)
        )
        let zeroWidthFrame = CGRect(x: 0, y: 0, width: frame.width - inset, height: 120)
        let withoutInset = try #require(
            ChartSelectionOverlay.selectedIndex(atX: 100, frame: zeroWidthFrame, inset: 0, count: count)
        )
        #expect(withInset == withoutInset)
    }

    // MARK: Window paging

    @Test
    func pagingStepsTheWindowBackward() throws {
        let oldest = today.addingTimeInterval(-100 * day)
        let paged = try #require(
            TrendLineChart.pageEndDate(from: today, direction: .previous, today: today, oldestSample: oldest)
        )
        #expect(abs(paged.timeIntervalSince(today) + 30 * day) < 1)
    }

    @Test
    func pagingClampsForwardAtToday() throws {
        let paged = try #require(
            TrendLineChart.pageEndDate(
                from: today.addingTimeInterval(-20 * day),
                direction: .next,
                today: today,
                oldestSample: nil
            )
        )
        // A forward page near today clamps to today instead of running
        // past it.
        #expect(Calendar.current.isDate(paged, inSameDayAs: today))
    }

    @Test
    func pagingForwardDoesNothingAtToday() {
        #expect(
            TrendLineChart.pageEndDate(from: today, direction: .next, today: today, oldestSample: nil) == nil
        )
    }

    @Test
    func pagingBackwardStopsAtTheOldestSample() {
        let oldest = today.addingTimeInterval(-35 * day)
        // A page whose end date would precede the oldest sample is
        // unreachable.
        #expect(
            TrendLineChart.pageEndDate(
                from: today.addingTimeInterval(-10 * day),
                direction: .previous,
                today: today,
                oldestSample: oldest
            ) == nil
        )
        // One page short of the bound is still reachable: from a window
        // ending 10 days ago, the page ends 40 days ago — inside a
        // 45-day history.
        let reachable = TrendLineChart.pageEndDate(
            from: today.addingTimeInterval(-10 * day),
            direction: .previous,
            today: today,
            oldestSample: today.addingTimeInterval(-45 * day)
        )
        #expect(reachable != nil)
    }

    @Test
    func pagingDragNeverReportsAnInspection() {
        // The 40 pt threshold separates the two gestures (AC-A2 /
        // AC-D13 coexistence): a super-threshold drag navigates.
        let drag = CGSize(width: -60, height: 2)
        #expect(ChartSelectionOverlay.isNavigationDrag(translation: drag))
        #expect(ChartSelectionOverlay.direction(translation: drag) == .next)
        // A sub-threshold drag inspects instead.
        let touch = CGSize(width: -25, height: 1)
        #expect(!ChartSelectionOverlay.isNavigationDrag(translation: touch))
        #expect(ChartSelectionOverlay.direction(translation: touch) == nil)
    }

    // MARK: Window label

    @Test
    func mostRecentWindowIsLabeledLastThirtyDays() {
        #expect(TrendLineChart.windowLabel(windowEnd: today, today: today) == "Last 30 days")
    }

    @Test
    func earlierWindowsCarryARangeLabel() {
        let windowEnd = today.addingTimeInterval(-30 * day)
        let label = TrendLineChart.windowLabel(windowEnd: windowEnd, today: today)
        #expect(label != "Last 30 days")
        #expect(label.contains(" – "))
    }

    // MARK: Empty state

    @Test
    func emptySeriesRendersTheEmptyState() throws {
        let chart = TrendLineChart(
            title: "Resting heart rate",
            unit: "bpm",
            accent: VitalPalette.heart,
            points: []
        )
        let image = ImageRenderer(content: chart).uiImage
        #expect(image != nil)
    }
}
