import Charts
import Domain
import SwiftUI

/// The day-range activity chart: the derived cumulative series (up to
/// ~1440 minute-level points per metric) rendered as a line/area plot —
/// per-point bars are impractical at that density. Follows the
/// HrDayCurveChart pattern: the fixed day x domain, the hour-based time
/// axis labels, the shared selection overlay and the super-threshold drag
/// day navigation. The week, month and year ranges keep the aggregated
/// `MetricBarChart` bars. Missing data shows the shared no-data
/// placeholder.
struct ActivityDayCurveChart: View {
    /// The plot height (the HTML day-curve mounts a 130 px viewBox).
    static let plotHeight: CGFloat = 130

    /// The line stroke width (the HTML curve line, `stroke-width: 2.6`).
    static let lineWidth: CGFloat = 2.6

    let title: String
    let unit: String
    let accent: Color
    let points: [ChartPoint]
    /// Day-change callback of a super-threshold horizontal drag.
    var onNavigate: ((ChartNavigationDirection) -> Void)? = nil

    var body: some View {
        if points.isEmpty {
            emptyPlaceholder
        } else {
            chart
                .frame(height: Self.plotHeight)
                .chartInspection(
                    points: points,
                    label: { point in
                        "\(NumberFormatters.decimal0(point.value)) \(unit) · \(DateFormatters.timeOfDay(point.date))"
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

    private var chart: some View {
        Chart {
            AreaPlot(
                points,
                x: .value("Time", \.date),
                yStart: .value(unit, \.value),
                yEnd: .value("Baseline", 0)
            )
            .interpolationMethod(.catmullRom)
            .foregroundStyle(accent.opacity(0.15))
            LinePlot(points, x: .value("Time", \.date), y: .value(unit, \.value))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(accent)
                .lineStyle(StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round, lineJoin: .round))
        }
        .chartXScale(domain: HrDayCurveChart.dayDomain(containing: points.first?.date ?? Date()))
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: HrDayCurveChart.timeAxisLabels(from: points.first?.date)) { axisValue in
                AxisValueLabel {
                    if let date = axisValue.as(Date.self) {
                        Text(Self.timeLabelFormatter.string(from: date))
                            .font(VitalType.chartTick)
                            .monospacedDigit()
                            .foregroundStyle(VitalPalette.ink3)
                    }
                }
            }
        }
    }

    /// The "H:mm" time label format of the day-curve axis (e.g. "6:00").
    private static var timeLabelFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = "H:mm"
        return formatter
    }

    private var emptyPlaceholder: some View {
        Text("No synced data for this period")
            .font(VitalType.bodyText)
            .foregroundStyle(VitalPalette.ink2)
            .frame(maxWidth: .infinity, minHeight: 60)
    }
}
