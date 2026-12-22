import SwiftUI

/// Garmin Connect-style stress detail (D8): date navigation, a circular
/// gauge with the day's overall score and category label, a restful-
/// moments summary, a 2x2 breakdown grid (Rest / Low / Medium / High with
/// the Garmin ranges) and a Daily Timeline rebuilt on the generalized
/// InspectableBarChart with a D/W/M/Y range switcher — 24 hourly
/// color-coded bars with activity markers for the selected day in the Day
/// range, daily average bars in Week/Month and monthly average bars in
/// Year. The gauge, breakdown, summary and date navigation stay day-scoped
/// and unchanged. Everything is derived from the persisted stress samples
/// by the screen view model — no new persistence.
struct StressDetailScreen: View {
    @ObservedObject var viewModel: StressDetailScreenViewModel

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                ChartRangeSwitcher(selection: $viewModel.selectedRange)
                dateNavigation
                dayContent
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Stress")
        .task(id: TimelineQuery(range: viewModel.selectedRange, date: viewModel.selectedDate)) {
            await viewModel.load()
        }
    }

    /// Date navigation header: ‹ Saturday, March 16 ›.
    private var dateNavigation: some View {
        HStack {
            Button {
                viewModel.shiftDay(by: -1)
            } label: {
                Image(systemName: "chevron.left")
            }
            Spacer()
            Text(viewModel.dateTitle)
                .font(.headline)
            Spacer()
            Button {
                viewModel.shiftDay(by: 1)
            } label: {
                Image(systemName: "chevron.right")
            }
        }
    }

    @ViewBuilder
    private var dayContent: some View {
        let daySamples = viewModel.samples(for: viewModel.selectedDate)
        if daySamples.isEmpty {
            placeholderCard
        } else {
            let dayStats = viewModel.deriveDayStats(samples: daySamples)
            VStack(alignment: .leading, spacing: 16) {
                gaugeCard(dayStats: dayStats)
                Text(viewModel.summarySentence(restDuration: dayStats.restDuration))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                breakdownCard(dayStats: dayStats)
                timelineCard(dayStats: dayStats)
            }
        }
    }

    // MARK: - Cards

    private func gaugeCard(dayStats: DayStats) -> some View {
        CardSurface {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .stroke(Color.primary.opacity(0.12), lineWidth: 10)
                    if let score = dayStats.averageScore {
                        Circle()
                            .trim(from: 0, to: CGFloat(score) / 100)
                            .stroke(
                                StressCategoryMapper.color(for: score),
                                style: StrokeStyle(lineWidth: 10, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                        Text("\(score)")
                            .font(.title.bold())
                    } else {
                        Text("—")
                            .font(.title.bold())
                    }
                }
                .frame(width: 120, height: 120)
                if let score = dayStats.averageScore {
                    Text("Overall · \(StressCategoryMapper.label(for: score))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func breakdownCard(dayStats: DayStats) -> some View {
        CardSurface {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                breakdownItem(
                    dotColor: Color(.systemGreen),
                    title: "Rest",
                    range: "0-25",
                    duration: dayStats.restDuration
                )
                breakdownItem(
                    dotColor: Color(.systemYellow),
                    title: "Low",
                    range: "26-50",
                    duration: dayStats.lowDuration
                )
                breakdownItem(
                    dotColor: Color(.systemOrange),
                    title: "Medium",
                    range: "51-75",
                    duration: dayStats.mediumDuration
                )
                breakdownItem(
                    dotColor: Color(.systemRed),
                    title: "High",
                    range: "76-100",
                    duration: dayStats.highDuration
                )
            }
        }
    }

    private func breakdownItem(dotColor: Color, title: String, range: String, duration: TimeInterval) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(title) \(range)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(DurationFormatters.detailed(duration))
                    .font(.caption.bold())
            }
        }
    }

    /// Daily Timeline card: the generalized bar chart loaded per range — 24
    /// hourly color-coded bars with activity markers for the selected day in
    /// the Day range, daily average bars in Week/Month, monthly average bars
    /// in Year. The legend and the day-scoped unmeasurable note stay.
    private func timelineCard(dayStats: DayStats) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text("Daily Timeline")
                    .font(.headline)
                InspectableBarChart(
                    title: "Stress",
                    unit: "stress",
                    tint: Color(.systemOrange),
                    points: viewModel.timelinePoints,
                    markers: viewModel.timelineMarkers
                )
                legendRow
                if viewModel.selectedRange == .day && dayStats.unmeasurableDuration > 0 {
                    Text("Unmeasurable \(DurationFormatters.detailed(dayStats.unmeasurableDuration))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var legendRow: some View {
        HStack(spacing: 12) {
            legendItem(color: Color(.systemGreen), title: "Rest")
            legendItem(color: Color(.systemYellow), title: "Low")
            legendItem(color: Color(.systemOrange), title: "Medium")
            legendItem(color: Color(.systemRed), title: "High")
            legendItem(color: Color.accentColor, title: "Active")
        }
        .font(.caption2)
    }

    private func legendItem(color: Color, title: String) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(title)
                .foregroundStyle(.secondary)
        }
    }

    private var placeholderCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text("Stress")
                    .font(.headline)
                Text("No synced data for this day")
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Nested types

    /// Task identity for the timeline loader: reloads when the range or the
    /// navigated day changes.
    private struct TimelineQuery: Equatable {
        let range: GraphRange
        let date: Date
    }
}
