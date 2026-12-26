import SwiftUI

/// Body Battery detail per the Vital redesign (plan section 5.5): a
/// Vital range switcher; the DAY view carries the day navigation row, the
/// hero card (the selected day's current level with the Charging/
/// Draining badge from the day's sample slope, a `SmoothAreaChart` on the
/// 0–100 domain, and the overnight-high takeaway) and the StatRow
/// (Min/Average/Max of the day's samples). The WEEK/MONTH/YEAR views keep
/// the same card grammar over the bucketed range series. The page mounts
/// the body-battery mesh through `cardPageBackground` (AC-M1). Missing
/// data renders the empty states — never a fabricated value.
struct BodyBatteryDetailScreen: View {
    @ObservedObject var viewModel: BodyBatteryDetailScreenViewModel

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
        .cardPageBackground(.bodyBattery)
        .navigationTitle(String(localized: "Body Battery"))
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
        if viewModel.dayPoints.isEmpty {
            placeholderCard
        } else {
            MetricCard(
                label: String(localized: "Body Battery"),
                value: viewModel.currentLevelValue,
                unit: String(localized: "%"),
                badge: viewModel.bodyBatteryBadge,
                chart: {
                    SmoothAreaChart(
                        title: String(localized: "Body Battery"),
                        unit: String(localized: "%"),
                        accent: VitalPalette.battery,
                        points: viewModel.dayPoints,
                        yDomain: 0...100,
                        onNavigate: { direction in
                            Task { await viewModel.shiftDay(by: direction == .next ? 1 : -1) }
                        }
                    )
                },
                takeaway: viewModel.bodyBatteryTakeaway,
                statRow: StatRow(
                    .init(label: String(localized: "Min"), value: viewModel.dayMinValue, unit: String(localized: "%")),
                    .init(
                        label: String(localized: "Average"),
                        value: viewModel.dayAverageValue,
                        unit: String(localized: "%")
                    ),
                    .init(label: String(localized: "Max"), value: viewModel.dayMaxValue, unit: String(localized: "%"))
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
                unit: String(localized: "%"),
                chart: {
                    SmoothAreaChart(
                        title: viewModel.rangeLabel,
                        unit: String(localized: "%"),
                        accent: VitalPalette.battery,
                        points: viewModel.rangePoints,
                        yDomain: 0...100,
                        domain: viewModel.selectedRange == .week ? ChartWindows.weekDomain() : nil
                    )
                },
                statRow: StatRow(
                    .init(
                        label: String(localized: "Min"),
                        value: viewModel.rangeMinValue,
                        unit: String(localized: "%")
                    ),
                    .init(
                        label: String(localized: "Average"),
                        value: viewModel.rangeAverageValue,
                        unit: String(localized: "%")
                    ),
                    .init(label: String(localized: "Max"), value: viewModel.rangeMaxValue, unit: String(localized: "%"))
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
