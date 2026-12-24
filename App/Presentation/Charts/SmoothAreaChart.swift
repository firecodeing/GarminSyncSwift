import Charts
import Domain
import SwiftUI

/// Smoothed metric curve with a soft vertical gradient fill under it —
/// the graph-first shape of the stress and Body Battery cards. The line
/// is a Catmull-Rom smoothed `LinePlot` (iOS 18 Charts plot API); the
/// fill fades from the accent at 25 % opacity at the curve to fully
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
    }

    private var chart: some View {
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
                    colors: [accent.opacity(0.25), accent.opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            LinePlot(points, x: .value("Time", \.date), y: .value(unit, \.value))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(accent)
        }
        .chartYScale(domain: yDomain ?? automaticDomain)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.hour())
                    .font(VitalType.caption)
                    .foregroundStyle(VitalPalette.ink3)
            }
        }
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
