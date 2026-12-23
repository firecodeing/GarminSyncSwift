import SwiftUI

/// Body Battery detail page for the Field Instrument redesign: a hero
/// metric with today's current level and the bare line chart of the
/// persisted body-battery samples, loaded per D/W/M/Y range by the screen
/// view model. The chart keeps the 0...100 y domain and shows bare
/// placeholder text when the selected range has no persisted data.
struct BodyBatteryDetailScreen: View {
    @ObservedObject var viewModel: BodyBatteryDetailScreenViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                ChartRangeSwitcher(selection: $viewModel.selectedRange)
                if let level = viewModel.currentLevel {
                    HeroMetric(
                        label: String(localized: "Body Battery"),
                        value: "\(level)",
                        caption: String(localized: "now")
                    )
                    chartSection
                } else {
                    placeholderText
                }
            }
            .padding(FieldLayout.screenInset)
        }
        .fieldPageBackground()
        .navigationTitle("Body Battery")
        .task(id: viewModel.selectedRange) {
            await viewModel.load()
        }
    }

    /// Bare line chart section: a section header over the chart, with no
    /// card surface around either.
    private var chartSection: some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
            Text("Levels")
                .font(FieldType.title)
                .foregroundStyle(FieldPalette.labelPrimary)
            InspectableLineChart(
                points: viewModel.chartPoints,
                unit: String(localized: "level"),
                tint: FieldPalette.green,
                yDomain: 0...100
            )
        }
    }

    private var placeholderText: some View {
        Text("No synced data yet")
            .font(FieldType.body)
            .foregroundStyle(FieldPalette.labelSecondary)
    }
}
