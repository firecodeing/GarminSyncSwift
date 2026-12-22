import SwiftUI

/// Body Battery detail page: today's current level card (unchanged) and the
/// restyled line chart of the persisted body-battery samples, loaded per
/// D/W/M/Y range by the screen view model. The chart keeps the 0...100
/// y domain and shows a "No synced data for this period" placeholder when
/// the selected range has no persisted data.
struct BodyBatteryDetailScreen: View {
    @ObservedObject var viewModel: BodyBatteryDetailScreenViewModel

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                ChartRangeSwitcher(selection: $viewModel.selectedRange)
                if let level = viewModel.currentLevel {
                    levelCard(level: level)
                    chartCard
                } else {
                    placeholderCard
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Body Battery")
        .task(id: viewModel.selectedRange) {
            await viewModel.load()
        }
    }

    private func levelCard(level: Int) -> some View {
        CardSurface {
            HStack(spacing: 12) {
                Image(systemName: BatterySymbolMapper.batterySymbol(for: level))
                    .font(.title2)
                    .foregroundStyle(Color(.systemGreen))
                Text("\(level)")
                    .font(.title2.bold())
                Text("now")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
    }

    private var chartCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text("Levels · \(viewModel.selectedRange.title)")
                    .font(.headline)
                InspectableLineChart(
                    points: viewModel.chartPoints,
                    unit: "level",
                    tint: Color(.systemGreen),
                    yDomain: 0...100
                )
            }
        }
    }

    private var placeholderCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text("Body Battery")
                    .font(.headline)
                Text("No synced data yet")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
