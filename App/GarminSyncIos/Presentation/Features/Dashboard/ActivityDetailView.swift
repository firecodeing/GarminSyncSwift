import SwiftUI

/// Activity detail page: interactive bar charts for the past 7 days —
/// steps, calories, active calories (Move), and intensive minutes
/// (moderate + vigorous per day). Each chart shows a "No synced data yet"
/// placeholder when its series is empty.
struct ActivityDetailView: View {
    let dailyActivity: [DailyActivityTotal]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                chartCard(title: "Steps (last 7 days)") {
                    InspectableBarChart(
                        title: "Steps",
                        unit: "steps",
                        tint: Color(.systemBlue),
                        points: dailyActivity.compactMap { total in
                            total.steps.map { (day: total.date, value: Double($0)) }
                        }
                    )
                }
                chartCard(title: "Calories (last 7 days)") {
                    InspectableBarChart(
                        title: "Calories",
                        unit: "kcal",
                        tint: Color(.systemOrange),
                        points: dailyActivity.compactMap { total in
                            total.calories.map { (day: total.date, value: $0) }
                        }
                    )
                }
                chartCard(title: "Active Calories (last 7 days)") {
                    InspectableBarChart(
                        title: "Active Calories",
                        unit: "kcal",
                        tint: Color(.systemPink),
                        points: dailyActivity.compactMap { total in
                            total.activeCalories.map { (day: total.date, value: $0) }
                        }
                    )
                }
                chartCard(title: "Intensive Minutes (last 7 days)") {
                    InspectableBarChart(
                        title: "Intensive Minutes",
                        unit: "min",
                        tint: Color(.systemGreen),
                        points: dailyActivity.compactMap { total in
                            intensiveMinutes(for: total).map { (day: total.date, value: Double($0)) }
                        }
                    )
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Activity")
    }

    /// Intensive minutes of a day: moderate + vigorous, or nil when the day
    /// carries neither value.
    private func intensiveMinutes(for total: DailyActivityTotal) -> Int? {
        if total.moderateMinutes == nil && total.vigorousMinutes == nil { return nil }
        return (total.moderateMinutes ?? 0) + (total.vigorousMinutes ?? 0)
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
