import Charts
import Domain
import SwiftUI

/// The intensity series' combined stacked bar chart (the user amendment:
/// "combine to 1 graph with 2 bars on top of each other"): one bar per
/// day — moderate minutes in blue at the bottom with vigorous minutes in
/// orange stacked on top — over the real per-day series, shared by the
/// intensity list card and the intensity detail page so both render the
/// same chart from the same days. Inspectable through the shared
/// `ChartSelectionOverlay` (the tooltip reports both components and the
/// day's total).
struct IntensityCharts: View {
    let days: [DailyIntensity]

    /// The moderate (bottom) segment accent.
    static let moderateColor = VitalPalette.stressBand1

    /// The vigorous (top) segment accent.
    static let vigorousColor = VitalPalette.stress

    var body: some View {
        if days.isEmpty {
            emptyPlaceholder
        } else {
            chart
                .frame(maxWidth: .infinity)
                .chartInspection(
                    points: inspectionPoints,
                    label: { point in
                        guard let day = days.first(where: { $0.day == point.date }) else {
                            return NumberFormatters.decimal0(point.value)
                        }
                        return String(
                            format: NSLocalizedString(
                                "%d + %d min · %@",
                                comment: "Intensity chart tooltip: moderate and vigorous minutes and the day"
                            ),
                            Int(day.moderateMinutes.rounded()),
                            Int(day.vigorousMinutes.rounded()),
                            DateFormatters.headerDate(point.date)
                        )
                    }
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "Intensity Distribution"))
                .accessibilityValue(
                    ChartAccessibility.chartValue(
                        title: String(localized: "Intensity Distribution"),
                        values: inspectionPoints.map(\.value),
                        unit: String(localized: "min")
                    )
                )
        }
    }

    private var chart: some View {
        Chart(days, id: \.day) { day in
            // Declared first, so the moderate segment sits at the bottom
            // of the day's bar; the vigorous segment stacks on top.
            BarMark(
                x: .value("Day", day.day),
                y: .value("Moderate", day.moderateMinutes)
            )
            .cornerRadius(2)
            .foregroundStyle(Self.moderateColor)
            BarMark(
                x: .value("Day", day.day),
                y: .value("Vigorous", day.vigorousMinutes)
            )
            .cornerRadius(2)
            .foregroundStyle(Self.vigorousColor)
        }
        // The week always shows in full: days without data render as
        // empty day cells with their date label.
        .chartXScale(domain: ChartWindows.weekDomain())
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 7)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                    .font(VitalType.caption)
                    .foregroundStyle(VitalPalette.ink3)
            }
        }
    }

    /// The inspection series: one point per day carrying the combined
    /// moderate + vigorous total.
    private var inspectionPoints: [ChartPoint] {
        days.map { day in
            ChartPoint(
                date: day.day,
                value: day.moderateMinutes + day.vigorousMinutes
            )
        }
    }

    private var emptyPlaceholder: some View {
        Text("No synced data for this period")
            .font(VitalType.bodyText)
            .foregroundStyle(VitalPalette.ink2)
            .frame(maxWidth: .infinity, minHeight: 60)
    }
}
