import Charts
import Domain
import SwiftUI

/// Smoothed trend line for long-range series (the 30-day HRV and resting
/// heart rate trends), with the mockup's optional chrome: a reference
/// band behind the line, a dashed average rule, and a dot on the latest
/// point. The line is a Catmull-Rom smoothed `LinePlot` (iOS 18 Charts
/// plot API).
///
/// In multi-day mode (`showsAxes`, the resting-trend amendment: "add y
/// and x bar") the chart draws visible axes: a y axis with 3 labeled
/// value gridlines derived from the series' min/max (hairline strokes,
/// `ink3` labels in the series' unit) and an x axis with 5 date labels
/// across the range — the y-axis labels occupy a documented left plot
/// inset the shared `ChartSelectionOverlay` accounts for. A horizontal
/// drag beyond the 40 pt threshold pages the 30-day window (AC-D13
/// capability): `onNavigate` receives the paging direction and the
/// owning view model loads the paged window through the series loader's
/// `now` anchor at `pageEndDate`.
struct TrendLineChart: View {
    let title: String
    let unit: String
    let accent: Color
    let points: [ChartPoint]
    /// Optional reference band behind the line, e.g. the persisted HRV
    /// baseline balanced range.
    var referenceBand: (range: ClosedRange<Double>, fillOpacity: Double)? = nil
    /// Optional dashed horizontal rule at the series average, drawn
    /// above the gridlines.
    var showsAverageRule = false
    /// Optional dot marking the latest point.
    var showsEndDot = false
    /// Multi-day mode with visible axes.
    var showsAxes = false
    /// Page-change callback of a super-threshold horizontal drag.
    var onNavigate: ((ChartNavigationDirection) -> Void)? = nil

    /// The paged window length in days.
    static let windowLengthDays = 30

    /// The left plot inset the y-axis labels occupy in `showsAxes`
    /// mode, for the selection x-mapping (the HTML `#hr-trend`
    /// `plotX0 = 26`).
    static let yAxisInset: CGFloat = 26

    /// The multi-day plot height (the HTML `#hr-trend` geometry:
    /// `plotTop 4 + plotH 52 + 20` for the x labels).
    static let axesPlotHeight: CGFloat = 76

    /// The line stroke width (the HTML `#hr-trend` line,
    /// `stroke-width: 2.4`).
    static let lineWidth: CGFloat = 2.4

    /// The dashed average rule's dash pattern and opacity (the HTML
    /// `#hr-trend` rule: `stroke-dasharray: 3 4`, `opacity: 0.55`).
    static let averageRuleDash: [CGFloat] = [3, 4]
    static let averageRuleOpacity = 0.55

    var body: some View {
        if points.isEmpty {
            emptyPlaceholder
        } else {
            chart
                .chartInspection(
                    points: points,
                    inset: showsAxes ? Self.yAxisInset : 0,
                    label: { point in
                        "\(NumberFormatters.decimal1(point.value)) \(unit) · \(DateFormatters.headerDate(point.date))"
                    },
                    onNavigate: onNavigate
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
                .accessibilityValue(
                    ChartAccessibility.chartValue(
                        title: title,
                        values: points.map(\.value),
                        unit: unit
                    )
                )
        }
    }

    @ViewBuilder
    private var chart: some View {
        if showsAxes {
            Chart { marks }
                // The HTML `#hr-trend` domain: expanded by ±1 unit around
                // the series min/max.
                .chartYScale(
                    domain: Self.expandedDomain(
                        min: points.map(\.value).min(),
                        max: points.map(\.value).max()
                    ) ?? automaticDomain
                )
                .chartYAxis { visibleYAxis }
                .chartXAxis { datedAxisLabels }
                .frame(height: Self.axesPlotHeight)
        } else {
            Chart { marks }
                .chartYAxis(.hidden)
                .chartXAxis { quietAxisLabels }
        }
    }

    /// The chart marks shared by both axis modes.
    @ChartContentBuilder
    private var marks: some ChartContent {
        if let band = referenceBand {
            RectangleMark(
                xStart: .value("Start", points.first?.date ?? Date()),
                xEnd: .value("End", points.last?.date ?? Date()),
                yStart: .value("Lower", band.range.lowerBound),
                yEnd: .value("Upper", band.range.upperBound)
            )
            .foregroundStyle(accent.opacity(band.fillOpacity))
        }
        if showsAverageRule {
            // Declared before the series so the dashed rule draws
            // beneath the data, above the gridlines.
            RuleMark(y: .value("Average", average))
                .foregroundStyle(VitalPalette.ink3.opacity(Self.averageRuleOpacity))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: Self.averageRuleDash))
        }
        LinePlot(points, x: .value("Date", \.date), y: .value(unit, \.value))
            .interpolationMethod(.catmullRom)
            .foregroundStyle(accent)
            .lineStyle(StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round))
        if showsEndDot, let last = points.last {
            PointMark(x: .value("Date", last.date), y: .value(unit, last.value))
                .foregroundStyle(accent)
                .symbolSize(30)
        }
    }

    /// The 5 x-axis label dates of the multi-day mode: the start, the
    /// quarter marks, and the end ("Mon D" format).
    private var datedAxisLabels: some AxisContent {
        let labelFormat = Date.FormatStyle.dateTime.month(.abbreviated).day()
        return AxisMarks(values: Self.xLabelDates(from: points.first?.date, to: points.last?.date)) { _ in
            AxisValueLabel(format: labelFormat)
                .font(VitalType.axisTick)
                .foregroundStyle(VitalPalette.ink3)
        }
    }

    /// The x axis of the single-day mode: automatic hour-style labels.
    private var quietAxisLabels: some AxisContent {
        let labelFormat = Date.FormatStyle.dateTime.month(.abbreviated).day()
        return AxisMarks(values: .automatic(desiredCount: 4)) { _ in
            AxisValueLabel(format: labelFormat)
                .font(VitalType.axisTick)
                .foregroundStyle(VitalPalette.ink3)
        }
    }

    /// The auto-scaled domain used when no explicit domain applies.
    private var automaticDomain: ClosedRange<Double> {
        let values = points.map(\.value)
        guard let min = values.min(), let max = values.max() else {
            return 0...1
        }
        return min...max
    }

    /// The visible multi-day y axis: 3 labeled gridlines derived from the
    /// series' min/max, hairline strokes, `ink3` labels as bare numbers
    /// (the HTML `#hr-trend` y labels carry no unit).
    private var visibleYAxis: some AxisContent {
        AxisMarks(values: Self.yGridlineValues(
            min: points.map(\.value).min(),
            max: points.map(\.value).max()
        )) { value in
            AxisGridLine()
                .foregroundStyle(VitalPalette.hairline)
            AxisValueLabel(centered: false) {
                if let gridValue = value.as(Double.self) {
                    Text("\(NumberFormatters.decimal0(gridValue))")
                        .font(VitalType.axisTick)
                        .monospacedDigit()
                        .foregroundStyle(VitalPalette.ink3)
                }
            }
        }
    }

    /// The series average; the rule is only drawn when there is data.
    private var average: Double {
        let values = points.map(\.value)
        guard !values.isEmpty else {
            return 0
        }
        return values.reduce(0, +) / Double(values.count)
    }

    private var emptyPlaceholder: some View {
        Text("No synced data for this period")
            .font(VitalType.bodyText)
            .foregroundStyle(VitalPalette.ink2)
            .frame(maxWidth: .infinity, minHeight: 60)
    }
}

extension TrendLineChart {
    /// The multi-day y domain: the series min/max expanded by ±1 unit
    /// (the HTML `#hr-trend` design: `min = data.min - 1`,
    /// `max = data.max + 1`); nil without data.
    static func expandedDomain(min: Double?, max: Double?) -> ClosedRange<Double>? {
        guard let min, let max else {
            return nil
        }
        return (min - 1)...(max + 1)
    }

    /// The 3 y-gridline values of a multi-day series, derived from its
    /// min/max: the minimum, the midpoint and the maximum.
    static func yGridlineValues(min: Double?, max: Double?) -> [Double] {
        guard let min, let max else {
            return []
        }
        return [min, (min + max) / 2, max]
    }

    /// The 5 x-axis label dates across a multi-day range: the start, the
    /// quarter marks, and the end.
    static func xLabelDates(from start: Date?, to end: Date?) -> [Date] {
        guard let start, let end, end > start else {
            return []
        }
        let span = end.timeIntervalSince(start)
        return [0.0, 0.25, 0.5, 0.75, 1.0].map {
            start.addingTimeInterval(span * $0)
        }
    }

    /// The end date of the 30-day window one page from `currentEnd` in
    /// `direction`, bounded by history: paging clamps at today (forward)
    /// and at the oldest persisted sample (backward — a page whose end
    /// date precedes the oldest sample is unreachable and yields nil).
    /// A `nil` oldest sample bounds only against today.
    static func pageEndDate(
        from currentEnd: Date,
        direction: ChartNavigationDirection,
        today: Date,
        oldestSample: Date?
    ) -> Date? {
        let length = TimeInterval(windowLengthDays * 24 * 60 * 60)
        switch direction {
        case .previous:
            let candidate = currentEnd.addingTimeInterval(-length)
            if let oldestSample, candidate < oldestSample {
                return nil
            }
            return candidate
        case .next:
            guard currentEnd < today else {
                return nil
            }
            let candidate = currentEnd.addingTimeInterval(length)
            return min(candidate, today)
        }
    }

    /// The label of a 30-day window: "Last 30 days" for the most recent
    /// window (ending today), a "Mar 13 – Apr 11" style range label for
    /// earlier windows.
    static func windowLabel(windowEnd: Date, today: Date) -> String {
        if Calendar.current.isDate(windowEnd, inSameDayAs: today) {
            return String(localized: "Last 30 days")
        }
        let length = TimeInterval(windowLengthDays * 24 * 60 * 60)
        return DateFormatters.rangeLabel(
            first: windowEnd.addingTimeInterval(-length),
            last: windowEnd
        )
    }
}
