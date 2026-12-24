import Domain
import SwiftUI

/// Sleep detail per the Vital redesign (plan section 5.2): a D/W/M/Y
/// range switcher; the DAY view carries the day navigation row, the hero
/// card (last night / selected night, asleep duration, score badge, night
/// window caption), the StatRow (Score / vs-average / bedtime variation),
/// the stages card (full-width stage strip with time ticks and tap
/// inspection, distribution rows) and the insight card; the WEEK card
/// shows the stacked stage bars with their average rule and the weakest
/// night takeaway; MONTH and YEAR show the same grammar over the existing
/// aggregations with a StatRow of averages. Missing data renders the
/// empty states — never a fabricated value. The page mounts the sleep
/// mesh through `cardPageBackground` (AC-M1).
struct SleepDetailScreen: View {
    @ObservedObject var viewModel: SleepDetailScreenViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: VitalLayout.sectionGap) {
                rangeSwitcher
                if viewModel.selectedRange == .day {
                    dayContent
                } else {
                    historyContent
                }
            }
            .padding(VitalLayout.screenInset)
        }
        .cardPageBackground(.sleep)
        .navigationTitle(String(localized: "Sleep"))
        .task(id: viewModel.selectedRange) {
            await viewModel.load()
        }
    }

    /// The D/W/M/Y range switcher in Vital styling (the Field
    /// ChartRangeSwitcher is deleted with the design system).
    private var rangeSwitcher: some View {
        HStack(spacing: 8) {
            ForEach(GraphRange.allCases, id: \.self) { range in
                Button(range.shortLabel) {
                    viewModel.selectedRange = range
                }
                .font(VitalType.pill)
                .foregroundStyle(viewModel.selectedRange == range ? .white : VitalPalette.ink2)
                .frame(minWidth: 38, minHeight: VitalLayout.pillHeight)
                .background(
                    viewModel.selectedRange == range ? VitalPalette.ready : VitalPalette.tint,
                    in: Capsule()
                )
            }
        }
    }

    // MARK: - Day

    @ViewBuilder
    private var dayContent: some View {
        DateNavRow(
            date: viewModel.selectedDate,
            canGoPrevious: viewModel.canGoPrevious,
            canGoNext: viewModel.canGoNext,
            onPrevious: { Task { await viewModel.shiftDay(by: -1) } },
            onNext: { Task { await viewModel.shiftDay(by: 1) } }
        )
        if viewModel.nightSession != nil {
            heroCard
            StatRow(
                .init(label: String(localized: "Score"), value: viewModel.scoreValue),
                .init(label: String(localized: "Vs your average"), value: viewModel.vsAverageValue ?? "—"),
                .init(label: String(localized: "Bedtime variation"), value: viewModel.bedtimeVariationValue)
            )
            stagesCard
            if let message = viewModel.sleepInsight {
                InsightCard(
                    accent: VitalPalette.sleepRem,
                    leadIn: String(localized: "What this means"),
                    message: message
                )
            }
        } else {
            placeholderCard
        }
    }

    /// The hero card: the selected night's asleep duration with the score
    /// badge and the night window caption beneath the value.
    private var heroCard: some View {
        MetricCard(
            label: viewModel.heroLabel,
            value: viewModel.asleepValue,
            unit: String(localized: "asleep"),
            secondaryLine: viewModel.nightWindowCaption,
            badge: viewModel.scoreBadge,
            chart: { EmptyView() }
        )
    }

    /// The stages card: the full-width stage strip with time ticks, the
    /// tap-inspection caption (AC-D5) and the distribution rows.
    private var stagesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "Stages through the night"))
                .font(VitalType.metric)
                .foregroundStyle(VitalPalette.ink)
            SleepStageStripView(
                segments: viewModel.stripSegments,
                showsTimeTicks: true,
                onInspect: { viewModel.selectedStripSegment = $0 }
            )
            if let segment = viewModel.selectedStripSegment {
                Text(viewModel.stripCaption(for: segment))
                    .font(VitalType.caption)
                    .foregroundStyle(VitalPalette.ink3)
            }
            ForEach(viewModel.stageDistribution, id: \.stage) { row in
                DistributionRow(
                    name: row.stage.localizedName,
                    color: row.stage.color,
                    duration: row.duration > 0 ? DurationFormatters.detailed(row.duration) : "—",
                    share: row.share
                )
            }
        }
        .padding(VitalLayout.cardPadding)
        .background(VitalPalette.card)
        .clipShape(RoundedRectangle(cornerRadius: VitalLayout.cardRadius))
        .overlay(
            RoundedRectangle(cornerRadius: VitalLayout.cardRadius)
                .strokeBorder(VitalPalette.hairline)
        )
    }

    // MARK: - WEEK / MONTH / YEAR

    @ViewBuilder
    private var historyContent: some View {
        let sessions = viewModel.series?.sleepSessions ?? []
        if sessions.isEmpty {
            placeholderText
        } else {
            switch viewModel.selectedRange {
            case .week:
                weekCard(sessions: sessions)
            case .month:
                monthCard(sessions: sessions)
            case .year:
                yearCard(sessions: sessions)
            case .day:
                EmptyView()
            }
        }
    }

    /// The week card: average-asleep value, the stacked stage bars with
    /// their dashed average rule, and the weakest-night takeaway.
    private func weekCard(sessions: [MyDayStatsSnapshot.SleepSession]) -> some View {
        MetricCard(
            label: String(localized: "This week"),
            value: DurationFormatters.detailed(viewModel.averageAsleep(sessions: sessions)),
            unit: String(localized: "asleep"),
            chart: {
                StackedStageBars(
                    title: String(localized: "This week"),
                    sessions: sessions
                )
            },
            takeaway: viewModel.weekTakeaway(sessions: sessions)
        )
    }

    /// The month card: the same grammar over the month's sessions plus a
    /// StatRow of averages.
    private func monthCard(sessions: [MyDayStatsSnapshot.SleepSession]) -> some View {
        VStack(alignment: .leading, spacing: VitalLayout.cardGap) {
            MetricCard(
                label: String(localized: "This month"),
                value: DurationFormatters.detailed(viewModel.averageAsleep(sessions: sessions)),
                unit: String(localized: "asleep"),
                chart: {
                    StackedStageBars(
                        title: String(localized: "This month"),
                        sessions: sessions
                    )
                }
            )
            averagesStatRow(sessions: sessions)
        }
    }

    /// The year card: monthly asleep totals as a bar chart plus a StatRow
    /// of averages.
    private func yearCard(sessions: [MyDayStatsSnapshot.SleepSession]) -> some View {
        let points = viewModel.monthlyBars(sessions: sessions).map { bar in
            ChartPoint(date: bar.id, value: (bar.deep + bar.light + bar.rem) / 60)
        }
        return VStack(alignment: .leading, spacing: VitalLayout.cardGap) {
            MetricCard(
                label: String(localized: "This year"),
                value: DurationFormatters.detailed(viewModel.averageAsleep(sessions: sessions)),
                unit: String(localized: "asleep"),
                chart: {
                    MetricBarChart(
                        title: String(localized: "This year"),
                        unit: String(localized: "min"),
                        accent: VitalPalette.sleepDeep,
                        points: points
                    )
                }
            )
            averagesStatRow(sessions: sessions)
        }
    }

    /// The StatRow of averages shared by the month and year cards.
    private func averagesStatRow(sessions: [MyDayStatsSnapshot.SleepSession]) -> some View {
        let averages = viewModel.stageAverages(sessions: sessions)
        return StatRow(
            .init(
                label: String(localized: "Avg asleep"),
                value: DurationFormatters.detailed(viewModel.averageAsleep(sessions: sessions))
            ),
            .init(
                label: String(localized: "Avg in bed"),
                value: DurationFormatters.detailed(viewModel.averageInBed(sessions: sessions))
            ),
            .init(
                label: String(localized: "Avg deep"),
                value: DurationFormatters.detailed(averages.deep)
            )
        )
    }

    // MARK: - Shared

    /// The empty-data card: "No synced data yet" inside a card surface.
    private var placeholderCard: some View {
        Text(String(localized: "No synced data yet"))
            .font(VitalType.bodyText)
            .foregroundStyle(VitalPalette.ink2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(VitalLayout.cardPadding)
            .background(VitalPalette.card)
            .clipShape(RoundedRectangle(cornerRadius: VitalLayout.cardRadius))
            .overlay(
                RoundedRectangle(cornerRadius: VitalLayout.cardRadius)
                    .strokeBorder(VitalPalette.hairline)
            )
    }

    private var placeholderText: some View {
        Text(String(localized: "No synced data for this period"))
            .font(VitalType.bodyText)
            .foregroundStyle(VitalPalette.ink2)
    }
}
