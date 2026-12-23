import Foundation
import SwiftUI

/// Heart Rate detail page for the Field Instrument redesign: a D/W/M/Y range
/// switcher under the header, a hero metric with the most recent bpm sample,
/// and the bare line chart loaded per range by the screen view model, with
/// tap/scrub inspection. The header carries the sample date as its subtitle.
/// The chart shows bare placeholder text when the selected range has no
/// persisted data.
struct HeartRateDetailScreen: View {
    @ObservedObject var viewModel: HeartRateDetailScreenViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                header
                ChartRangeSwitcher(selection: $viewModel.selectedRange)
                HeroMetric(
                    label: String(localized: "Heart Rate"),
                    value: viewModel.latestHeartRate.map { String($0) } ?? "—",
                    unit: String(localized: "bpm")
                )
                InspectableLineChart(
                    points: viewModel.chartPoints,
                    unit: String(localized: "bpm"),
                    tint: FieldPalette.red
                )
            }
            .padding(FieldLayout.screenInset)
        }
        .fieldPageBackground()
        .task(id: viewModel.selectedRange) {
            await viewModel.load()
        }
    }

    /// Custom large-title header with the sample-date subtitle.
    private var header: some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing4) {
            Text("Heart Rate")
                .font(FieldType.display)
                .foregroundStyle(FieldPalette.labelPrimary)
            if let sampleDateText = viewModel.sampleDateText {
                Text("Sampled \(sampleDateText)")
                    .font(FieldType.caption)
                    .foregroundStyle(FieldPalette.labelSecondary)
            }
        }
    }
}
