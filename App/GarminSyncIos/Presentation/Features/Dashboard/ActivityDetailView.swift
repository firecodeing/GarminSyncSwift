import Foundation
import SwiftUI

/// Activity detail page: the D11 separate cards for the metrics removed from
/// the Summary Activity card — a Move/Exercise rings card reusing
/// ActivityRingsView and metric rows for floors climbed, distance and total
/// calories for the latest day, each showing a "No synced data yet"
/// placeholder when its data is missing — followed by one D/W/M/Y range
/// switcher and the restyled bar charts for steps, calories, active calories
/// and intensive minutes, each loaded per range through the injected loader.
/// The header carries the last sync date as its subtitle (D9).
struct ActivityDetailView: View {
    let dailyActivity: [DailyActivityTotal]
    let lastSyncDate: Date?
    let loadSeries: GraphSeriesLoader

    @State private var selectedRange: GraphRange = .day
    @State private var series: [GraphSeriesSnapshot.Metric: GraphSeriesSnapshot] = [:]

    /// The four chart metrics sharing the one range switcher.
    private static let chartMetrics: [GraphSeriesSnapshot.Metric] = [
        .steps, .calories, .activeCalories, .intensiveMinutes,
    ]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                header
                ChartRangeSwitcher(selection: $selectedRange)
                ringsCard
                latestMetricsCard
                chartCard(title: "Steps · \(selectedRange.title)") {
                    InspectableBarChart(
                        title: "Steps",
                        unit: "steps",
                        tint: Color(.systemBlue),
                        points: barPoints(for: .steps)
                    )
                }
                chartCard(title: "Calories · \(selectedRange.title)") {
                    InspectableBarChart(
                        title: "Calories",
                        unit: "kcal",
                        tint: Color(.systemOrange),
                        points: barPoints(for: .calories)
                    )
                }
                chartCard(title: "Active Calories · \(selectedRange.title)") {
                    InspectableBarChart(
                        title: "Active Calories",
                        unit: "kcal",
                        tint: Color(.systemPink),
                        points: barPoints(for: .activeCalories)
                    )
                }
                chartCard(title: "Intensive Minutes · \(selectedRange.title)") {
                    InspectableBarChart(
                        title: "Intensive Minutes",
                        unit: "min",
                        tint: Color(.systemGreen),
                        points: barPoints(for: .intensiveMinutes)
                    )
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .task(id: selectedRange) {
            var loaded: [GraphSeriesSnapshot.Metric: GraphSeriesSnapshot] = [:]
            for metric in Self.chartMetrics {
                if let snapshot = await loadSeries(metric, selectedRange, Date()) {
                    loaded[metric] = snapshot
                }
            }
            series = loaded
        }
    }

    /// Custom large-title header with the sync-date subtitle (D9).
    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Activity")
                .font(.largeTitle.bold())
            if let lastSyncDate {
                Text("Synced \(formatShortDate(lastSyncDate))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// The most recent day that has any synced activity data, the same day
    /// the Summary Activity card shows (D10/D11).
    private var latestActivityTotal: DailyActivityTotal? {
        dailyActivity.last { total in
            total.steps != nil || total.calories != nil || total.activeCalories != nil
                || total.distance != nil || total.ascent != nil
        }
    }

    /// The two rings of the latest day, outermost first: Move (the day's
    /// active calories against the daily goal) and Exercise (the day's
    /// intensive minutes against the daily goal). Goals and tints are the
    /// shared constants on ActivityRingsView. Missing values render as
    /// empty rings with a "No synced data yet" caption (D11).
    private var activityRings: [ActivityRingsView.Ring] {
        [
            ActivityRingsView.Ring(
                label: "Move",
                value: latestActivityTotal?.activeCalories,
                goal: ActivityRingsView.moveGoalCalories,
                unit: "KCAL",
                color: ActivityRingsView.moveRingColor
            ),
            ActivityRingsView.Ring(
                label: "Exercise",
                value: latestActivityTotal.flatMap { intensiveMinutes(for: $0) }.map { Double($0) },
                goal: ActivityRingsView.exerciseGoalMinutes,
                unit: "MIN",
                color: ActivityRingsView.exerciseRingColor
            ),
        ]
    }

    /// D11 rings card: the Move/Exercise rings removed from the Summary
    /// card, reusing the existing ActivityRingsView component.
    private var ringsCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text("Move / Exercise")
                    .font(.headline)
                ActivityRingsView(rings: activityRings)
            }
        }
    }

    /// D11 metric card: floors climbed, distance and total calories for the
    /// latest day, each row showing a "No synced data yet" placeholder when
    /// its value is missing.
    private var latestMetricsCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 10) {
                metricRow(
                    label: "Floors climbed",
                    valueText: latestActivityTotal?.ascent.map { formatNumber($0) }
                )
                metricRow(
                    label: "Distance",
                    valueText: latestActivityTotal?.distance.map { formatDistance($0) }
                )
                metricRow(
                    label: "Total Calories",
                    valueText: latestActivityTotal?.calories.map { formatNumber($0) }
                )
            }
        }
    }

    @ViewBuilder
    private func metricRow(label: String, valueText: String?) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.caption)
            Spacer()
            if let valueText {
                Text(valueText)
                    .font(.title3.bold())
            } else {
                Text("No synced data yet")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Bar points of one chart metric for the loaded range.
    private func barPoints(for metric: GraphSeriesSnapshot.Metric) -> [InspectableBarChart.BarPoint] {
        (series[metric]?.points ?? []).map {
            InspectableBarChart.BarPoint(day: $0.date, value: $0.value)
        }
    }

    /// Intensive minutes of a day: moderate + vigorous, or nil when the day
    /// carries neither value.
    private func intensiveMinutes(for total: DailyActivityTotal) -> Int? {
        if total.moderateMinutes == nil && total.vigorousMinutes == nil { return nil }
        return (total.moderateMinutes ?? 0) + (total.vigorousMinutes ?? 0)
    }

    private func chartCard<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.headline)
                content()
            }
        }
    }

    private func formatShortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, HH:mm"
        return formatter.string(from: date)
    }

    private func formatNumber(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 1
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    private func formatDistance(_ meters: Double) -> String {
        if meters >= 1000 {
            return "\(formatNumber(meters / 1000)) km"
        }
        return "\(Int(meters)) m"
    }
}
