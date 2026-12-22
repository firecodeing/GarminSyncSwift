import SwiftUI

/// Body Battery detail page: today's current level card (unchanged) and the
/// restyled line chart of the persisted body-battery samples, loaded per
/// D/W/M/Y range through the injected loader. The chart keeps the 0...100
/// y domain and shows a "No synced data for this period" placeholder when
/// the selected range has no persisted data.
struct BodyBatteryDetailView: View {
    let stats: MyDayStatsSnapshot.BodyBatteryStats
    let loadSeries: GraphSeriesLoader

    @State private var selectedRange: GraphRange = .day
    @State private var series: GraphSeriesSnapshot?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                ChartRangeSwitcher(selection: $selectedRange)
                if let level = stats.currentLevel {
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
        .task(id: selectedRange) {
            series = await loadSeries(.bodyBattery, selectedRange, Date())
        }
    }

    private func levelCard(level: Int) -> some View {
        CardSurface {
            HStack(spacing: 12) {
                Image(systemName: batterySymbol(for: level))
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
                Text("Levels · \(selectedRange.title)")
                    .font(.headline)
                InspectableLineChart(
                    points: chartPoints,
                    unit: "level",
                    tint: Color(.systemGreen),
                    yDomain: 0...100
                )
            }
        }
    }

    private var chartPoints: [InspectableLineChart.LinePoint] {
        (series?.points ?? []).map {
            InspectableLineChart.LinePoint(timestamp: $0.date, value: $0.value)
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

    private func batterySymbol(for level: Int) -> String {
        switch level {
        case ..<25: return "battery.25"
        case ..<50: return "battery.50"
        case ..<75: return "battery.75"
        default: return "battery.100"
        }
    }
}
