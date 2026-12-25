import Domain
import SwiftUI

/// Stress detail per the Vital redesign (plan section 5.4): a Vital
/// range switcher; the DAY view carries the day navigation row, the hero
/// card (the selected day's average with the `StressCategoryMapper`
/// badge, the banded `StressLevelBarChart` of the day's samples with
/// activity markers kept — AC-D7 — and the spike-bucket takeaway) and the
/// StatRow (Rest/Low/Medium/High minutes from the existing `DayStats`).
/// The WEEK/MONTH/YEAR views show the bucketed series as a
/// `MetricBarChart` card with a StatRow of min/average/max. The page
/// mounts the stress mesh through `cardPageBackground` (AC-M1). Missing
/// data renders the empty states — never a fabricated value.
struct StressDetailScreen: View {
    @ObservedObject var viewModel: StressDetailScreenViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: VitalLayout.sectionGap) {
                VitalRangeSwitcher(selection: $viewModel.selectedRange)
                if viewModel.selectedRange == .day {
                    dayContent
                } else {
                    rangeContent
                }
            }
            .padding(VitalLayout.pageInsets)
        }
        .cardPageBackground(.stress)
        .navigationTitle(String(localized: "Stress"))
        .task(id: viewModel.selectedRange) {
            await viewModel.load()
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
        if viewModel.samples(for: viewModel.selectedDate).isEmpty {
            placeholderCard
        } else {
            MetricCard(
                label: String(localized: "Stress"),
                value: viewModel.stressValue,
                badge: viewModel.stressBadge,
                chart: {
                    StressLevelBarChart(
                        title: String(localized: "Stress"),
                        points: viewModel.dayChartPoints,
                        markers: viewModel.dayMarkers,
                        onNavigate: { direction in
                            Task { await viewModel.shiftDay(by: direction == .next ? 1 : -1) }
                        }
                    )
                },
                takeaway: viewModel.spikeTakeaway,
                statRow: StatRow(
                    .init(label: String(localized: "Rest"), value: viewModel.restMinutesValue),
                    .init(label: String(localized: "Low"), value: viewModel.lowMinutesValue),
                    .init(label: String(localized: "Medium"), value: viewModel.mediumMinutesValue),
                    .init(label: String(localized: "High"), value: viewModel.highMinutesValue)
                )
            )
        }
    }

    // MARK: - WEEK / MONTH / YEAR

    private var rangeContent: some View {
        VStack(alignment: .leading, spacing: VitalLayout.cardGap) {
            MetricCard(
                label: viewModel.rangeLabel,
                value: viewModel.rangeValue,
                chart: {
                    MetricBarChart(
                        title: viewModel.rangeLabel,
                        unit: String(localized: "stress"),
                        accent: VitalPalette.stress,
                        points: viewModel.rangePoints,
                        domain: viewModel.selectedRange == .week ? ChartWindows.weekDomain() : nil
                    )
                },
                statRow: StatRow(
                    .init(label: String(localized: "Min"), value: viewModel.rangeMinValue),
                    .init(label: String(localized: "Average"), value: viewModel.rangeAverageValue),
                    .init(label: String(localized: "Max"), value: viewModel.rangeMaxValue)
                )
            )
        }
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
            .vitalCardShadow()
    }
}
