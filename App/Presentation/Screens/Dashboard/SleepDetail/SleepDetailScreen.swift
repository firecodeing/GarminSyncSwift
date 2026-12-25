import SwiftUI

/// Sleep detail per the Vital redesign and the HTML parity revision
/// (plan section 5): the custom `DetailNavRow` (native bar hidden), the
/// restyled `DateNavRow` above the hero card, the hero card (last night /
/// selected night, asleep duration, score badge, night window caption,
/// and the Score / Vs your average / Bedtime variation stat row INSIDE
/// the card), the stages card (full-width 44 pt stage strip with time
/// ticks and tap inspection, distribution rows), the permanent "This
/// week" card (average asleep, stacked stage bars with their average
/// rule and day letters, weakest-night takeaway) and the insight card.
/// There is no range switcher and no month/year content. Missing data
/// renders the empty states — never a fabricated value (the bedtime
/// variation cell keeps the honest value, never the mockup's unsourced
/// consistency percentage). The page mounts the sleep mesh through
/// `cardPageBackground` (AC-M1).
struct SleepDetailScreen: View {
    @ObservedObject var viewModel: SleepDetailScreenViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: VitalLayout.sectionGap) {
                DetailNavRow(title: String(localized: "Sleep")) {
                    EmptyView()
                }
                DateNavRow(
                    date: viewModel.selectedDate,
                    canGoPrevious: viewModel.canGoPrevious,
                    canGoNext: viewModel.canGoNext,
                    onPrevious: { Task { await viewModel.shiftDay(by: -1) } },
                    onNext: { Task { await viewModel.shiftDay(by: 1) } }
                )
                if viewModel.nightSession != nil {
                    heroCard
                    stagesCard
                } else {
                    placeholderCard
                }
                weekCard
                if let message = viewModel.sleepInsight {
                    InsightCard(
                        accent: VitalPalette.sleepRem,
                        leadIn: String(localized: "What this means:"),
                        message: message
                    )
                }
            }
            .padding(VitalLayout.pageInsets)
        }
        .cardPageBackground(.sleep)
        .navigationTitle(String(localized: "Sleep"))
        .navigationBarHidden(true)
        .task {
            await viewModel.load()
        }
    }

    /// The hero card: the selected night's asleep duration as h/m value
    /// parts followed by the full-size "asleep" word (the HTML `7h 42m
    /// asleep` grammar), the score-plus-band badge, the night window
    /// caption, and the stat row inside the card (Score / Vs your
    /// average / Bedtime variation — the honest value, an em dash when
    /// nil).
    private var heroCard: some View {
        MetricCard(
            label: viewModel.heroLabel,
            value: viewModel.asleepValueParts == nil ? viewModel.asleepValue : nil,
            valueParts: viewModel.asleepValueParts,
            valueSuffix: viewModel.asleepValueParts == nil ? nil : String(localized: "asleep"),
            badge: viewModel.scoreBadge,
            chart: { EmptyView() },
            takeaway: viewModel.nightWindowCaption,
            statRow: StatRow(
                .init(label: String(localized: "Score"), value: viewModel.scoreValue),
                .init(label: String(localized: "Vs your average"), value: viewModel.vsAverageValue ?? "—"),
                .init(label: String(localized: "Bedtime variation"), value: viewModel.bedtimeVariationValue)
            )
        )
    }

    /// The stages card: the full-width 44 pt stage strip with time ticks
    /// and drag-to-navigate nights, the always-present strip caption row
    /// (the HTML `.strip-caption`: the drag hint, swapped to the tapped
    /// segment's detail) at the HTML 8 pt gap, and the distribution rows
    /// at the HTML 9 pt gap.
    private var stagesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "Stages through the night"))
                .font(VitalType.metric)
                .foregroundStyle(VitalPalette.ink)
            VStack(alignment: .leading, spacing: 8) {
                SleepStageStripView(
                    segments: viewModel.stripSegments,
                    showsTimeTicks: true,
                    onInspect: { viewModel.selectedStripSegment = $0 },
                    onNavigate: { direction in
                        Task { await viewModel.shiftDay(by: direction == .next ? 1 : -1) }
                    },
                    segmentHeight: 44
                )
                stripCaptionRow
            }
            VStack(alignment: .leading, spacing: 9) {
                ForEach(viewModel.stageDistribution, id: \.stage) { row in
                    DistributionRow(
                        name: row.stage.localizedName,
                        color: row.stage.color,
                        duration: row.durationText,
                        share: row.share
                    )
                }
            }
        }
        .padding(VitalLayout.cardPadding)
        .background(VitalPalette.card)
        .clipShape(RoundedRectangle(cornerRadius: VitalLayout.cardRadius))
        .overlay(
            RoundedRectangle(cornerRadius: VitalLayout.cardRadius)
                .strokeBorder(VitalPalette.hairline)
        )
        .vitalCardShadow()
    }

    /// The always-present strip caption row (the HTML `.strip-caption`:
    /// 12 pt semibold `ink2`, min-height 15): the localized drag hint,
    /// swapped to the tapped segment's detail (AC-D5). The exactly-8 pt
    /// strip-to-caption gap is the enclosing 8 pt VStack spacing.
    private var stripCaptionRow: some View {
        Text(viewModel.stripCaptionText)
            .font(VitalType.caption)
            .monospacedDigit()
            .foregroundStyle(VitalPalette.ink2)
            .frame(minHeight: 15, alignment: .leading)
    }

    /// The permanent "This week" card: the average-asleep value as h/m
    /// parts followed by the full-size "average" word (the HTML `7h 21m
    /// average` grammar), the stacked stage bars with their dashed
    /// average rule and day letters, and the weakest-night takeaway.
    private var weekCard: some View {
        MetricCard(
            label: String(localized: "This week"),
            value: viewModel.weekAverageValueParts == nil ? "—" : nil,
            valueParts: viewModel.weekAverageValueParts,
            valueSuffix: viewModel.weekAverageValueParts == nil ? nil : String(localized: "average"),
            chart: {
                StackedStageBars(
                    title: String(localized: "This week"),
                    sessions: viewModel.weekSessions,
                    domain: ChartWindows.weekDomain()
                )
            },
            takeaway: viewModel.weekCardTakeaway
        )
    }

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
            .vitalCardShadow()
    }
}
