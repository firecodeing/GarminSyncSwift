import Charts
import SwiftUI

struct DashboardChartsView: View {
    let heartRateHistory: [HeartRatePoint]
    let dailyActivity: [DailyActivityTotal]

    var body: some View {
        VStack(spacing: 16) {
            heartRateSection
            stepsSection
            caloriesSection
        }
    }

    private var heartRateSection: some View {
        chartCard {
            Text("Heart Rate (last 24 h)")
                .font(.headline)
                .foregroundStyle(.red)
            if heartRateHistory.isEmpty {
                emptyPlaceholder
            } else {
                Chart(heartRateHistory, id: \.timestamp) { point in
                    LineMark(
                        x: .value("Time", point.timestamp),
                        y: .value("Heart Rate (bpm)", point.heartRate)
                    )
                    .foregroundStyle(.red)
                }
                .frame(height: 160)
                .accessibilityLabel(
                    "Heart rate line chart for the last 24 hours with \(heartRateHistory.count) samples"
                )
            }
        }
    }

    private var stepsSection: some View {
        barSection(
            title: "Steps (last 7 days)",
            unit: "Steps",
            tint: .green,
            points: dailyActivity.compactMap { total in
                total.steps.map { BarPoint(day: total.date, value: Double($0)) }
            }
        )
    }

    private var caloriesSection: some View {
        barSection(
            title: "Calories (last 7 days)",
            unit: "Calories",
            tint: .orange,
            points: dailyActivity.compactMap { total in
                total.calories.map { BarPoint(day: total.date, value: $0) }
            }
        )
    }

    @ViewBuilder
    private func barSection(title: String, unit: String, tint: Color, points: [BarPoint]) -> some View {
        chartCard {
            Text(title)
                .font(.headline)
                .foregroundStyle(tint)
            if points.isEmpty {
                emptyPlaceholder
            } else {
                Chart(points) { point in
                    BarMark(
                        x: .value("Day", point.day),
                        y: .value(unit, point.value)
                    )
                    .foregroundStyle(tint)
                }
                .frame(height: 160)
                .accessibilityLabel("\(title) bar chart: \(accessibilitySummary(for: points))")
            }
        }
    }

    private func chartCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            content()
        }
        .padding()
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private func accessibilitySummary(for points: [BarPoint]) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"
        return points.map { point in
            "\(formatter.string(from: point.day)): \(point.value)"
        }.joined(separator: ", ")
    }

    private var emptyPlaceholder: some View {
        Text("No synced data yet")
            .foregroundStyle(.secondary)
    }

    private struct BarPoint: Identifiable {
        let day: Date
        let value: Double

        var id: Date { day }
    }
}
