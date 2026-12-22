import Charts
import SwiftUI

/// Body Battery detail page: today's current level and a 24 h line chart of
/// the persisted body-battery samples. Pure view over the snapshot slice;
/// shows a placeholder when no data is synced.
struct BodyBatteryDetailView: View {
    let stats: MyDayStatsSnapshot.BodyBatteryStats

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if let level = stats.currentLevel {
                    levelCard(level: level)
                    chartCard(title: "Today (24 h)") {
                        if stats.samples.isEmpty {
                            Text("No synced data yet")
                                .foregroundStyle(.secondary)
                        } else {
                            levelChart
                        }
                    }
                } else {
                    placeholderCard
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Body Battery")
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

    private var levelChart: some View {
        Chart(stats.samples, id: \.timestamp) { point in
            LineMark(
                x: .value("Time", point.timestamp),
                y: .value("Level", Double(point.level))
            )
            .foregroundStyle(Color(.systemGreen))
        }
        .frame(height: 160)
        .chartYScale(domain: 0...100)
        .accessibilityLabel("Body battery level over the last 24 hours with \(stats.samples.count) samples")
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
