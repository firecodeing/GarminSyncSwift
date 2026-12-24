import Charts
import Domain
import SwiftUI

/// Plain accent bar chart with day or month x-axis labels — the activity
/// and insights series shape. Bar heights come straight from the series;
/// an empty series shows the shared no-data placeholder.
struct MetricBarChart: View {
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
                .chartInspection(
                    points: points,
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

    private var chart: some View {
        Chart(points, id: \.date) { point in
            BarMark(
                x: .value("Day", point.date),
                y: .value(unit, point.value),
                width: .fixed(18)
            )
            .cornerRadius(2)
            .foregroundStyle(accent)
        }
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 7)) { _ in
                AxisValueLabel(format: xLabelFormat)
                    .font(VitalType.caption)
                    .foregroundStyle(VitalPalette.ink3)
            }
        }
    }

    /// X-axis label format inferred from the visible span: day letters
    /// for a week, month-and-day for longer ranges.
    private var xLabelFormat: Date.FormatStyle {
        guard
            let first = points.first?.date,
            let last = points.last?.date else
        {
            return .dateTime.weekday(.narrow)
        }
        let span = last.timeIntervalSince(first)
        if span <= 8 * 24 * 60 * 60 {
            return .dateTime.weekday(.narrow)
        }
        return .dateTime.month(.abbreviated).day()
    }

    private var emptyPlaceholder: some View {
        Text("No synced data for this period")
            .font(VitalType.bodyText)
            .foregroundStyle(VitalPalette.ink2)
            .frame(maxWidth: .infinity, minHeight: 60)
    }
}
