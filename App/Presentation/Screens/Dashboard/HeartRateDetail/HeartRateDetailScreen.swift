import Foundation
import SwiftUI

/// Heart Rate detail per the Vital redesign (plan section 5.3): the
/// live-style chip with the latest persisted sample (A3, today-gated),
/// the resting hero card (derived resting bpm of the selected date, delta
/// badge, takeaway vs the 30-day average, Min/Average/Max StatRow of the
/// day's series), the day navigation row above the minute-by-minute card
/// (HrDayCurveChart with Garmin-style zone coloring, zone band, min/max
/// annotations and the shared selection overlay — AC-D10/AC-D11), the
/// 30-day resting trend card with visible axes, inspection and window
/// paging (AC-D12/AC-D13), and the heart-accent insight card. Missing
/// data renders the empty states — never a fabricated value. The page
/// mounts the heart-rate mesh through `cardPageBackground` (AC-M1).
struct HeartRateDetailScreen: View {
    @ObservedObject var viewModel: HeartRateDetailScreenViewModel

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
            .padding(VitalLayout.screenInset)
        }
        .cardPageBackground(.heartRate)
        .navigationTitle(String(localized: "Heart Rate"))
        .task(id: viewModel.selectedRange) {
            await viewModel.load()
        }
    }

    // MARK: - Day

    @ViewBuilder
    private var dayContent: some View {
        liveChipRow
        restingSection
        DateNavRow(
            date: viewModel.selectedDate,
            canGoPrevious: viewModel.canGoPrevious,
            canGoNext: viewModel.canGoNext,
            onPrevious: { Task { await viewModel.shiftDay(by: -1) } },
            onNext: { Task { await viewModel.shiftDay(by: 1) } }
        )
        minuteCard
        trendCard
        if let message = viewModel.insightMessage {
            InsightCard(
                accent: VitalPalette.heart,
                leadIn: String(localized: "What this means"),
                message: message
            )
        }
    }

    // MARK: - WEEK / MONTH / YEAR (F1)

    /// The range cards (F1): the bucketed range series as a trend chart
    /// with the same card grammar and a StatRow of min/average/max.
    private var rangeContent: some View {
        VStack(alignment: .leading, spacing: VitalLayout.cardGap) {
            MetricCard(
                label: viewModel.rangeLabel,
                value: viewModel.rangeValue,
                unit: String(localized: "bpm"),
                chart: {
                    TrendLineChart(
                        title: viewModel.rangeLabel,
                        unit: String(localized: "bpm"),
                        accent: VitalPalette.heart,
                        points: viewModel.rangePoints,
                        showsEndDot: true
                    )
                }
            )
            StatRow(
                .init(label: String(localized: "Min"), value: viewModel.rangeMinValue, unit: String(localized: "bpm")),
                .init(
                    label: String(localized: "Average"),
                    value: viewModel.rangeAverageValue,
                    unit: String(localized: "bpm")
                ),
                .init(label: String(localized: "Max"), value: viewModel.rangeMaxValue, unit: String(localized: "bpm"))
            )
        }
    }

    /// The live-style chip (A3): the latest persisted heart-rate sample,
    /// gated to today; omitted otherwise.
    @ViewBuilder
    private var liveChipRow: some View {
        if let bpm = viewModel.latestHeartRate {
            HStack {
                Spacer()
                HStack(spacing: 6) {
                    Circle()
                        .fill(VitalPalette.heart)
                        .frame(width: 7, height: 7)
                    Text(
                        String(
                            format: NSLocalizedString("%d now", comment: "Heart rate live chip"),
                            bpm
                        )
                    )
                    .font(VitalType.pill)
                    .monospacedDigit()
                    .foregroundStyle(VitalPalette.heartText)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(VitalPalette.card)
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(VitalPalette.hairline))
            }
        }
    }

    /// The resting hero card (AC-D4): hidden with a placeholder when the
    /// selected date has no derived resting value.
    @ViewBuilder
    private var restingSection: some View {
        if let restingValue = viewModel.restingValueForSelectedDate {
            MetricCard(
                label: String(localized: "Resting"),
                value: "\(restingValue)",
                unit: String(localized: "bpm"),
                badge: viewModel.restingDeltaBadge,
                chart: { EmptyView() },
                takeaway: viewModel.restingTakeaway
            )
            StatRow(
                .init(label: String(localized: "Min"), value: viewModel.dayMinValue, unit: String(localized: "bpm")),
                .init(
                    label: String(localized: "Average"),
                    value: viewModel.dayAverageValue,
                    unit: String(localized: "bpm")
                ),
                .init(label: String(localized: "Max"), value: viewModel.dayMaxValue, unit: String(localized: "bpm"))
            )
        } else {
            placeholderCard
        }
    }

    /// The minute-by-minute card: the selected day's zone-colored curve
    /// with the fixed zone band, min/max annotations, the shared
    /// selection overlay (value + zone + time) and super-threshold drag
    /// day navigation (AC-D10/AC-D11).
    private var minuteCard: some View {
        MetricCard(
            label: String(localized: "Minute by minute"),
            value: viewModel.dayAverageValue,
            unit: String(localized: "bpm"),
            chart: {
                HrDayCurveChart(
                    title: String(localized: "Heart Rate"),
                    points: viewModel.dayPoints,
                    onNavigate: { direction in
                        Task { await viewModel.shiftDay(by: direction == .next ? 1 : -1) }
                    }
                )
            },
            takeaway: viewModel.peakTakeaway
        )
    }

    /// The 30-day resting trend card: visible axes, the dashed average
    /// rule, touch inspection and window paging (AC-D12/AC-D13). The
    /// value line shows the current window.
    private var trendCard: some View {
        MetricCard(
            label: String(localized: "Resting trend"),
            value: viewModel.restingTrendWindowLabel,
            chart: {
                TrendLineChart(
                    title: String(localized: "Resting trend"),
                    unit: String(localized: "bpm"),
                    accent: VitalPalette.heart,
                    points: viewModel.restingTrendPoints,
                    showsAverageRule: true,
                    showsAxes: true,
                    onNavigate: { direction in
                        Task { await viewModel.pageTrend(direction: direction) }
                    }
                )
            },
            takeaway: viewModel.trendTakeaway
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
    }
}
