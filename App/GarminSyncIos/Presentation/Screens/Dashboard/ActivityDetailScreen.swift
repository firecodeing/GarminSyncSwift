import Foundation
import SwiftUI

/// Activity detail page: the D11 separate cards for the metrics removed from
/// the Summary Activity card — a Move/Exercise rings card reusing
/// ActivityRingsView and metric rows for floors climbed, distance and total
/// calories for the latest day, each showing a "No synced data yet"
/// placeholder when its data is missing — followed by one D/W/M/Y range
/// switcher and the restyled bar charts for steps, calories, active calories
/// and intensive minutes, each loaded per range by the screen view model.
/// The header carries the last sync date as its subtitle (D9).
struct ActivityDetailScreen: View {
    @ObservedObject var viewModel: ActivityDetailScreenViewModel

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                header
                ChartRangeSwitcher(selection: $viewModel.selectedRange)
                ringsCard
                latestMetricsCard
                chartCard(title: "Steps · \(viewModel.selectedRange.title)") {
                    InspectableBarChart(
                        title: "Steps",
                        unit: "steps",
                        tint: Color(.systemBlue),
                        points: viewModel.barPoints(for: .steps)
                    )
                }
                chartCard(title: "Calories · \(viewModel.selectedRange.title)") {
                    InspectableBarChart(
                        title: "Calories",
                        unit: "kcal",
                        tint: Color(.systemOrange),
                        points: viewModel.barPoints(for: .calories)
                    )
                }
                chartCard(title: "Active Calories · \(viewModel.selectedRange.title)") {
                    InspectableBarChart(
                        title: "Active Calories",
                        unit: "kcal",
                        tint: Color(.systemPink),
                        points: viewModel.barPoints(for: .activeCalories)
                    )
                }
                chartCard(title: "Intensive Minutes · \(viewModel.selectedRange.title)") {
                    InspectableBarChart(
                        title: "Intensive Minutes",
                        unit: "min",
                        tint: Color(.systemGreen),
                        points: viewModel.barPoints(for: .intensiveMinutes)
                    )
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .task(id: viewModel.selectedRange) {
            await viewModel.load()
        }
    }

    /// Custom large-title header with the sync-date subtitle (D9).
    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Activity")
                .font(.largeTitle.bold())
            if let lastSyncDate = viewModel.lastSyncDate {
                Text("Synced \(DateFormatters.shortDateTime(lastSyncDate))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// D11 rings card: the Move/Exercise rings removed from the Summary
    /// card, reusing the existing ActivityRingsView component.
    private var ringsCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text("Move / Exercise")
                    .font(.headline)
                ActivityRingsView(rings: viewModel.activityRings)
            }
        }
    }

    /// D11 metric card: floors climbed, distance and total calories for the
    /// latest day, each row showing a "No synced data yet" placeholder when
    /// its value is missing.
    private var latestMetricsCard: some View {
        let total = viewModel.latestActivityTotal
        return CardSurface {
            VStack(alignment: .leading, spacing: 10) {
                metricRow(
                    label: "Floors climbed",
                    valueText: total?.ascent.map { NumberFormatters.decimal1($0) }
                )
                metricRow(
                    label: "Distance",
                    valueText: total?.distance.map { NumberFormatters.distance($0) }
                )
                metricRow(
                    label: "Total Calories",
                    valueText: total?.calories.map { NumberFormatters.decimal1($0) }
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
}
