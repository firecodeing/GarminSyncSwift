import Domain
import SwiftUI

/// Garmin Connect-style stress detail, restyled for the Field Instrument
/// redesign: date navigation, an unboxed circular gauge with the day's
/// overall score and category label in palette colors, a restful-moments
/// summary, the breakdown as metric rows (Rest / Low / Medium / High with
/// the Garmin ranges) and the Daily Timeline on the generalized
/// InspectableBarChart with a D/W/M/Y range switcher — 24 hourly
/// color-coded bars with activity markers for the selected day in the Day
/// range, daily average bars in Week/Month and monthly average bars in
/// Year. The gauge, breakdown, summary and date navigation stay day-scoped
/// and unchanged in behavior. Everything is derived from the persisted
/// stress samples by the screen view model — no new persistence. Missing
/// data shows bare placeholder text, never a card.
struct StressDetailScreen: View {
    @ObservedObject var viewModel: StressDetailScreenViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                ChartRangeSwitcher(selection: $viewModel.selectedRange)
                dateNavigation
                dayContent
            }
            .padding(FieldLayout.screenInset)
        }
        .fieldPageBackground()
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
                    .foregroundStyle(FieldPalette.garminBlue)
            }
            .accessibilityLabel(String(localized: "Previous day"))
            Spacer()
            Text(viewModel.dateTitle)
                .font(FieldType.title)
                .foregroundStyle(FieldPalette.labelPrimary)
            Spacer()
            Button {
                viewModel.shiftDay(by: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .foregroundStyle(FieldPalette.garminBlue)
            }
            .accessibilityLabel(String(localized: "Next day"))
        }
    }

    @ViewBuilder
    private var dayContent: some View {
        let daySamples = viewModel.samples(for: viewModel.selectedDate)
        if daySamples.isEmpty {
            placeholderText
        } else {
            let dayStats = viewModel.deriveDayStats(samples: daySamples)
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                gaugeSection(dayStats: dayStats)
                Text(viewModel.summarySentence(restDuration: dayStats.restDuration))
                    .font(FieldType.body)
                    .foregroundStyle(FieldPalette.labelSecondary)
                breakdownRows(dayStats: dayStats)
                timelineSection(dayStats: dayStats)
            }
        }
    }

    // MARK: - Sections

    /// Circular gauge: a divider-colored track with the score arc in the
    /// category's palette color, the score centered in the numeric style.
    private func gaugeSection(dayStats: DayStats) -> some View {
        VStack(spacing: FieldLayout.spacing8) {
            ZStack {
                Circle()
                    .stroke(FieldPalette.labelSecondary.opacity(0.2), lineWidth: 10)
                if let score = dayStats.averageScore {
                    Circle()
                        .trim(from: 0, to: CGFloat(score) / 100)
                        .stroke(
                            StressCategoryMapper.color(for: score),
                            style: StrokeStyle(lineWidth: 10, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                    Text("\(score)")
                        .font(FieldType.numeric)
                        .foregroundStyle(FieldPalette.labelPrimary)
                        .minimumScaleFactor(0.5)
                } else {
                    Text("—")
                        .font(FieldType.numeric)
                        .foregroundStyle(FieldPalette.labelSecondary)
                }
            }
            .frame(width: 120, height: 120)
            if let score = dayStats.averageScore {
                Text("Overall · \(StressCategoryMapper.label(for: score))")
                    .font(FieldType.caption)
                    .foregroundStyle(FieldPalette.labelSecondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// Garmin-range breakdown as metric rows: Rest / Low / Medium / High
    /// with their duration for the selected day.
    private func breakdownRows(dayStats: DayStats) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            MetricRow(
                title: String(localized: "Rest 0-25"),
                value: DurationFormatters.detailed(dayStats.restDuration),
                showsDivider: true
            )
            MetricRow(
                title: String(localized: "Low 26-50"),
                value: DurationFormatters.detailed(dayStats.lowDuration),
                showsDivider: true
            )
            MetricRow(
                title: String(localized: "Medium 51-75"),
                value: DurationFormatters.detailed(dayStats.mediumDuration),
                showsDivider: true
            )
            MetricRow(
                title: String(localized: "High 76-100"),
                value: DurationFormatters.detailed(dayStats.highDuration)
            )
        }
    }

    /// Daily Timeline section: the generalized bar chart loaded per range —
    /// 24 hourly color-coded bars with activity markers for the selected day
    /// in the Day range, daily average bars in Week/Month, monthly average
    /// bars in Year. The legend and the day-scoped unmeasurable note stay.
    private func timelineSection(dayStats: DayStats) -> some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
            Text("Daily Timeline")
                .font(FieldType.title)
                .foregroundStyle(FieldPalette.labelPrimary)
            InspectableBarChart(
                title: String(localized: "Stress"),
                unit: String(localized: "stress"),
                tint: FieldPalette.orange,
                points: viewModel.timelinePoints,
                markers: viewModel.timelineMarkers
            )
            legendRow
            if viewModel.selectedRange == .day && dayStats.unmeasurableDuration > 0 {
                Text("Unmeasurable \(DurationFormatters.detailed(dayStats.unmeasurableDuration))")
                    .font(FieldType.caption)
                    .foregroundStyle(FieldPalette.labelSecondary)
            }
        }
    }

    private var legendRow: some View {
        HStack(spacing: FieldLayout.spacing12) {
            legendItem(color: FieldPalette.green, title: String(localized: "Rest"))
            legendItem(color: FieldPalette.amber, title: String(localized: "Low"))
            legendItem(color: FieldPalette.orange, title: String(localized: "Medium"))
            legendItem(color: FieldPalette.red, title: String(localized: "High"))
            legendItem(color: FieldPalette.garminBlue, title: String(localized: "Active"))
        }
    }

    private func legendItem(color: Color, title: String) -> some View {
        HStack(spacing: FieldLayout.spacing4) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(title)
                .font(FieldType.caption)
                .foregroundStyle(FieldPalette.labelSecondary)
        }
    }

    private var placeholderText: some View {
        Text("No synced data for this day")
            .font(FieldType.body)
            .foregroundStyle(FieldPalette.labelSecondary)
    }

    // MARK: - Nested types

    /// Task identity for the timeline loader: reloads when the range or the
    /// navigated day changes.
    private struct TimelineQuery: Equatable {
        let range: GraphRange
        let date: Date
    }
}
