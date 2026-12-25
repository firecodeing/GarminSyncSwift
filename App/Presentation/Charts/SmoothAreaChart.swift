import Charts
import Domain
import SwiftUI

/// Smoothed metric curve with a soft vertical gradient fill under it —
/// the graph-first shape of the stress and Body Battery cards. The line
/// is a Catmull-Rom smoothed `LinePlot` (iOS 18 Charts plot API); the
/// fill fades from the accent at 22 % opacity at the curve to fully
/// transparent at the baseline. Missing data shows the shared
/// no-data placeholder — values are never fabricated.
struct SmoothAreaChart: View {
    let title: String
    let unit: String
    let accent: Color
    let points: [ChartPoint]
    /// Fixed y domain (Body Battery uses 0...100); nil auto-scales and
    /// fills down to zero.
    var yDomain: ClosedRange<Double>? = nil
    /// Fixed x domain: in the week range the chart always spans the
    /// full 7 days (`ChartWindows.weekDomain`); nil auto-fits the axis
    /// to the data.
    var domain: ClosedRange<Date>? = nil
    /// Day-change callback of a super-threshold horizontal drag.
    var onNavigate: ((ChartNavigationDirection) -> Void)? = nil
    /// Compact axis-free mode for the dashboard mini chart (the HTML
    /// `#mini-battery`): smoothed line plus gradient fill, no axis
    /// labels or gridlines.
    var isCompact = false

    /// The compact (dashboard mini) plot height (the HTML `#mini-battery`
    /// mounts a 60 px viewBox).
    static let compactPlotHeight: CGFloat = 60

    /// The line stroke width (the HTML `#mini-battery` line,
    /// `stroke-width: 2.4`).
    static let lineWidth: CGFloat = 2.4

    /// The gradient fill's top opacity at the curve (the HTML battery
    /// gradient's top stop, `stop-opacity: 0.22`).
    static let fillTopOpacity = 0.22

    var body: some View {
        if points.isEmpty {
            emptyPlaceholder
        } else {
            inspected(chartWithAxis)
        }
    }

    /// The chart with its x axis: hidden in compact (axis-free dashboard
    /// mini) mode, hour labels otherwise. Compact mode pins the HTML
    /// 60 pt plot height.
    @ViewBuilder
    private var chartWithAxis: some View {
        if isCompact {
            chart
                .chartXAxis(.hidden)
                .frame(height: Self.compactPlotHeight)
        } else {
            chart.chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.hour())
                        .font(VitalType.caption)
                        .foregroundStyle(VitalPalette.ink3)
                }
            }
        }
    }

    /// The shared touch inspection and VoiceOver summary of the chart.
    private func inspected(_ content: some View) -> some View {
        content
            .chartInspection(
                points: points,
                label: { point in
                    "\(NumberFormatters.decimal1(point.value)) \(unit) · \(DateFormatters.timeOfDay(point.date))"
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

    @ViewBuilder
    private var chart: some View {
        if let domain {
            configuredChart.chartXScale(domain: domain)
        } else {
            configuredChart
        }
    }

    private var configuredChart: some View {
        Chart {
            AreaPlot(
                points,
                x: .value("Time", \.date),
                yStart: .value(unit, \.value),
                yEnd: .value("Baseline", baseline)
            )
            .interpolationMethod(.catmullRom)
            .foregroundStyle(
                LinearGradient(
                    colors: [accent.opacity(Self.fillTopOpacity), accent.opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            LinePlot(points, x: .value("Time", \.date), y: .value(unit, \.value))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(accent)
                .lineStyle(StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round))
        }
        .chartYScale(domain: yDomain ?? automaticDomain)
        .chartYAxis(.hidden)
    }

    /// The floor the gradient fill fades into.
    private var baseline: Double {
        yDomain?.lowerBound ?? 0
    }

    /// Auto-scaled y domain starting at zero for a clean gradient fill.
    private var automaticDomain: ClosedRange<Double> {
        let maxValue = points.map(\.value).max() ?? 0
        return 0...Swift.max(maxValue, 1)
    }

    private var emptyPlaceholder: some View {
        Text("No synced data for this period")
            .font(VitalType.bodyText)
            .foregroundStyle(VitalPalette.ink2)
            .frame(maxWidth: .infinity, minHeight: 60)
    }
}
