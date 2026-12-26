import Foundation
import SwiftUI

/// Heart Rate detail per the Vital redesign and the HTML parity revision
/// (plan section 6): the native inline navigation header (user
/// amendment: sub pages use the native iOS navigation bar) with the
/// plain live chip in its trailing toolbar slot, the resting hero card
/// (derived resting bpm of the selected date, delta badge, takeaway vs
/// the 30-day average, and the Min/Average/Max stat row INSIDE the
/// card), the restyled `DateNavRow` below the hero and above the minute
/// card, the "Today, minute by minute" card (title only, zone-colored
/// curve on the fixed 44-150 domain), the "Resting trend" card with
/// axes, average rule, end dot and window paging, and the heart-accent
/// insight card. There is no range switcher and no range cards. Missing
/// data renders the empty states — never a fabricated value. The page
/// mounts the heart-rate mesh through `cardPageBackground` (AC-M1).
struct HeartRateDetailScreen: View {
    @ObservedObject var viewModel: HeartRateDetailScreenViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: VitalLayout.sectionGap) {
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
                        leadIn: String(localized: "What this means:"),
                        message: message
                    )
                }
            }
            .padding(VitalLayout.pageInsets)
        }
        .cardPageBackground(.heartRate)
        .navigationTitle(String(localized: "Heart Rate"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                liveChip
            }
        }
        .task {
            await viewModel.load()
            viewModel.startLive()
        }
        .onDisappear {
            viewModel.stopLive()
        }
    }

    /// The plain live chip (the HTML `.live-chip`): a 7 pt `heart` pulse
    /// dot plus the view model's "N now" text in 12 pt bold `heartText` —
    /// no capsule, no border — gated to today's latest persisted sample
    /// (A3); omitted when none exists.
    @ViewBuilder
    private var liveChip: some View {
        if let chipText = viewModel.liveChipText {
            HStack(spacing: 6) {
                Circle()
                    .fill(VitalPalette.heart)
                    .frame(width: 7, height: 7)
                Text(chipText)
                    .font(VitalType.pill)
                    .monospacedDigit()
                    .foregroundStyle(VitalPalette.heartText)
            }
        }
    }

    /// The resting hero card (AC-D4): label "Resting", value with unit
    /// "bpm", the delta badge, the takeaway vs the 30-day average, and
    /// the Min/Average/Max stat row inside the card. Hidden with a
    /// placeholder when the selected date has no derived resting value.
    @ViewBuilder
    private var restingSection: some View {
        if let restingValue = viewModel.restingValueForSelectedDate {
            MetricCard(
                label: String(localized: "Resting"),
                value: "\(restingValue)",
                unit: String(localized: "bpm"),
                badge: viewModel.restingDeltaBadge,
                chart: { EmptyView() },
                takeaway: viewModel.restingTakeaway,
                statRow: StatRow(
                    .init(
                        label: String(localized: "Min"),
                        value: viewModel.dayMinValue,
                        unit: String(localized: "bpm")
                    ),
                    .init(
                        label: String(localized: "Average"),
                        value: viewModel.dayAverageValue,
                        unit: String(localized: "bpm")
                    ),
                    .init(
                        label: String(localized: "Max"),
                        value: viewModel.dayMaxValue,
                        unit: String(localized: "bpm")
                    )
                )
            )
        } else {
            placeholderCard
        }
    }

    /// The minute-by-minute card: the title only ("Today, minute by
    /// minute", or the selected day's title when navigated — no big
    /// value, per the HTML), the zone-colored curve with the fixed zone
    /// band, min/max annotations, time labels, the shared selection
    /// overlay and super-threshold drag day navigation (AC-D10/AC-D11),
    /// and the day's peak takeaway.
    private var minuteCard: some View {
        MetricCard(
            label: viewModel.minuteCardTitle,
            chart: {
                HrDayCurveChart(
                    title: String(localized: "Heart Rate"),
                    points: viewModel.dayPoints,
                    boundaries: viewModel.zoneBoundaries,
                    onNavigate: { direction in
                        Task { await viewModel.shiftDay(by: direction == .next ? 1 : -1) }
                    }
                )
            },
            takeaway: viewModel.peakTakeaway
        )
    }

    /// The 30-day resting trend card: visible axes, the dashed average
    /// rule, the end dot, touch inspection and window paging
    /// (AC-D12/AC-D13). The value line shows the current window.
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
                    showsEndDot: true,
                    showsAxes: true,
                    onNavigate: { direction in
                        Task { await viewModel.pageTrend(direction: direction) }
                    }
                )
            },
            takeaway: viewModel.trendTakeaway,
            // The visible y axis reserves a leading label column inside
            // the chart frame; the card's text lines up with the plot.
            contentLeadingInset: TrendLineChart.yAxisInset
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
