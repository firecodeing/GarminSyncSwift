import Foundation
import SwiftUI

/// Heart Rate detail page: a D/W/M/Y range switcher under the header, the
/// restyled line chart loaded per range by the screen view model, and
/// tap/scrub inspection. The header carries the sample date as its subtitle
/// (D9). The chart shows a "No synced data for this period" placeholder when
/// the selected range has no persisted data.
struct HeartRateDetailScreen: View {
    @ObservedObject var viewModel: HeartRateDetailScreenViewModel

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                header
                ChartRangeSwitcher(selection: $viewModel.selectedRange)
                CardSurface {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Heart Rate · \(viewModel.selectedRange.title)")
                            .font(.headline)
                        InspectableLineChart(
                            points: viewModel.chartPoints,
                            unit: "bpm",
                            tint: Color(.systemRed)
                        )
                    }
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .task(id: viewModel.selectedRange) {
            await viewModel.load()
        }
    }

    /// Custom large-title header with the sample-date subtitle (D9).
    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Heart Rate")
                .font(.largeTitle.bold())
            if let sampleDateText = viewModel.sampleDateText {
                Text("Sampled \(sampleDateText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
