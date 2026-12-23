import Foundation
import SwiftUI

/// Activity detail page for the Field Instrument redesign: a steps hero
/// metric for the latest day, an unboxed ActivityRingsView, metric rows for
/// floors climbed, distance and total calories, and bare bar charts for
/// steps, calories, active calories and intensive minutes — one D/W/M/Y
/// range switcher drives every chart. The header carries the last sync date
/// as its subtitle. Missing data shows bare placeholder text, never a card.
struct ActivityDetailScreen: View {
    @ObservedObject var viewModel: ActivityDetailScreenViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                header
                ChartRangeSwitcher(selection: $viewModel.selectedRange)
                stepsHero
                ActivityRingsView(rings: viewModel.activityRings)
                latestMetrics
                chartSection(
                    title: String(localized: "Steps"),
                    unit: String(localized: "steps"),
                    tint: FieldPalette.garminBlue,
                    points: viewModel.barPoints(for: .steps)
                )
                chartSection(
                    title: String(localized: "Calories"),
                    unit: String(localized: "kcal"),
                    tint: FieldPalette.orange,
                    points: viewModel.barPoints(for: .calories)
                )
                chartSection(
                    title: String(localized: "Active Calories"),
                    unit: String(localized: "kcal"),
                    tint: FieldPalette.red,
                    points: viewModel.barPoints(for: .activeCalories)
                )
                chartSection(
                    title: String(localized: "Intensive Minutes"),
                    unit: String(localized: "min"),
                    tint: FieldPalette.green,
                    points: viewModel.barPoints(for: .intensiveMinutes)
                )
            }
            .padding(FieldLayout.screenInset)
        }
        .fieldPageBackground()
        .task(id: viewModel.selectedRange) {
            await viewModel.load()
        }
    }

    /// Custom large-title header with the sync-date subtitle.
    private var header: some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing4) {
            Text("Activity")
                .font(FieldType.display)
                .foregroundStyle(FieldPalette.labelPrimary)
            if let lastSyncDate = viewModel.lastSyncDate {
                Text("Synced \(DateFormatters.shortDateTime(lastSyncDate))")
                    .font(FieldType.caption)
                    .foregroundStyle(FieldPalette.labelSecondary)
            }
        }
    }

    /// Steps hero metric for the latest day with any synced activity data.
    @ViewBuilder
    private var stepsHero: some View {
        if let total = viewModel.latestActivityTotal {
            HeroMetric(
                label: String(localized: "Steps"),
                value: total.steps.map { NumberFormatters.integer($0) } ?? "—",
                caption: DateFormatters.weekdayLabel(total.date)
            )
        }
    }

    /// Floors climbed, distance and total calories for the latest day as
    /// metric rows; a bare placeholder when no day has synced data.
    @ViewBuilder
    private var latestMetrics: some View {
        let total = viewModel.latestActivityTotal
        if total == nil {
            Text("No synced data yet")
                .font(FieldType.body)
                .foregroundStyle(FieldPalette.labelSecondary)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                MetricRow(
                    title: String(localized: "Floors climbed"),
                    value: total?.ascent.map { NumberFormatters.decimal1($0) } ?? "—",
                    showsDivider: true
                )
                MetricRow(
                    title: String(localized: "Distance"),
                    value: total?.distance.map { NumberFormatters.distance($0) } ?? "—",
                    showsDivider: true
                )
                MetricRow(
                    title: String(localized: "Total Calories"),
                    value: total?.calories.map { NumberFormatters.decimal1($0) } ?? "—"
                )
            }
        }
    }

    /// One bare chart section: a section header over the chart, with no
    /// card surface around either.
    private func chartSection(
        title: String,
        unit: String,
        tint: Color,
        points: [InspectableBarChart.BarPoint]
    ) -> some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
            Text(title)
                .font(FieldType.title)
                .foregroundStyle(FieldPalette.labelPrimary)
            InspectableBarChart(title: title, unit: unit, tint: tint, points: points)
        }
    }
}
