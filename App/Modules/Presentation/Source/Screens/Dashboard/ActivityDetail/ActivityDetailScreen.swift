import Domain
import Foundation
import SwiftUI

/// Activity detail per the Vital redesign (plan section 5.7): a Vital
/// range switcher shared by the four metric cards; the DAY view carries
/// the day navigation row, the steps hero card (the selected day's steps
/// with the A8-goal takeaway and the day's steps chart) and the StatRow
/// (active calories / distance / floors per A5 / intensive minutes — the
/// activity-rings information moved into the StatRow). The Calories, Active
/// Calories and Intensive Minutes cards each render their range series in
/// the activity accent: a `MetricBarChart` for the aggregated week/month/
/// year ranges and a line/area `ActivityDayCurveChart` for the derived
/// cumulative day series.
/// The page mounts the activity mesh through `cardPageBackground`
/// (AC-M1). Missing data renders em-dash paths — never a fabricated
/// value.
struct ActivityDetailScreen: View {
    @ObservedObject var viewModel: ActivityDetailScreenViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: VitalLayout.sectionGap) {
                VitalRangeSwitcher(selection: $viewModel.selectedRange)
                if viewModel.selectedRange == .day {
                    DateNavRow(
                        date: viewModel.selectedDate,
                        canGoPrevious: viewModel.canGoPrevious,
                        canGoNext: viewModel.canGoNext,
                        onPrevious: { Task { await viewModel.shiftDay(by: -1) } },
                        onNext: { Task { await viewModel.shiftDay(by: 1) } }
                    )
                }
                stepsCard
                metricCard(for: .calories, label: String(localized: "Calories"), unit: String(localized: "kcal"))
                metricCard(
                    for: .activeCalories,
                    label: String(localized: "Active Calories"),
                    unit: String(localized: "kcal")
                )
                metricCard(
                    for: .intensiveMinutes,
                    label: String(localized: "Intensive Minutes"),
                    unit: String(localized: "min")
                )
            }
            .padding(VitalLayout.pageInsets)
        }
        .cardPageBackground(.activity)
        .navigationTitle(String(localized: "Activity"))
        .task(id: viewModel.selectedRange) {
            await viewModel.load()
        }
    }

    /// The steps hero card: the range's steps total (the selected day's
    /// single total in the Day range) with the goal takeaway in the Day
    /// view.
    private var stepsCard: some View {
        MetricCard(
            label: String(localized: "Steps"),
            value: viewModel.rangeTotalValue(for: .steps),
            chart: {
                if viewModel.selectedRange == .day {
                    // The day range plots the derived cumulative series as
                    // a line/area curve — per-point bars are impractical at
                    // the minute-level density.
                    ActivityDayCurveChart(
                        title: String(localized: "Steps"),
                        unit: String(localized: "steps"),
                        accent: MetricAccent.activity.color,
                        points: viewModel.metricPoints(for: .steps),
                        onNavigate: { direction in
                            Task { await viewModel.shiftDay(by: direction == .next ? 1 : -1) }
                        }
                    )
                } else {
                    MetricBarChart(
                        title: String(localized: "Steps"),
                        unit: String(localized: "steps"),
                        accent: MetricAccent.activity.color,
                        points: viewModel.metricPoints(for: .steps),
                        domain: viewModel.selectedRange == .week ? ChartWindows.weekDomain() : nil
                    )
                }
            },
            takeaway: viewModel.selectedRange == .day ? viewModel.stepsTakeaway : nil,
            statRow: viewModel.selectedRange == .day
                ? StatRow(
                    .init(
                        label: String(localized: "Active calories"),
                        value: viewModel.activeCaloriesValue,
                        unit: String(localized: "kcal")
                    ),
                    .init(label: String(localized: "Distance"), value: viewModel.distanceValue),
                    .init(label: String(localized: "Floors"), value: viewModel.floorsValue),
                    .init(
                        label: String(localized: "Intensive minutes"),
                        value: viewModel.intensiveMinutesValue,
                        unit: String(localized: "min")
                    )
                )
                : nil
        )
    }

    /// One metric card: the range's total with its series chart in the
    /// activity accent.
    private func metricCard(
        for metric: GraphSeriesSnapshot.Metric,
        label: String,
        unit: String
    ) -> some View {
        MetricCard(
            label: label,
            value: viewModel.rangeTotalValue(for: metric),
            unit: unit,
            chart: {
                if viewModel.selectedRange == .day {
                    // The day range plots the derived cumulative series as
                    // a line/area curve — per-point bars are impractical at
                    // the minute-level density.
                    ActivityDayCurveChart(
                        title: label,
                        unit: unit,
                        accent: MetricAccent.activity.color,
                        points: viewModel.metricPoints(for: metric),
                        onNavigate: { direction in
                            Task { await viewModel.shiftDay(by: direction == .next ? 1 : -1) }
                        }
                    )
                } else {
                    MetricBarChart(
                        title: label,
                        unit: unit,
                        accent: MetricAccent.activity.color,
                        points: viewModel.metricPoints(for: metric),
                        domain: viewModel.selectedRange == .week ? ChartWindows.weekDomain() : nil
                    )
                }
            }
        )
    }
}
