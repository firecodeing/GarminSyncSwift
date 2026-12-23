import Domain
import SwiftUI

/// Apple Health-style sleep detail, restyled for the Field Instrument
/// redesign: a D/W/M/Y range switcher. The DAY view shows a time-asleep hero
/// metric and a connected sleep stages chart — bordered stage blocks at
/// their stage level joined by connectors with concave fillets, an adaptive
/// time grid, pinned stage labels, pinch zoom and tap inspection, with a
/// caption showing the selected segment's stage and time range. The WEEK,
/// MONTH and YEAR views show average time in bed / asleep in a metrics grid,
/// one labeled stacked stage bar per day with tap annotations, and the stage
/// averages as metric rows. The YEAR view aggregates the sessions into 12
/// monthly stacked bars. All content loads per range through the screen view
/// model; empty ranges show bare placeholder text. The view keeps pure
/// presentation — layout, colors and chart rendering — while the view model
/// owns the hypnogram and aggregation derivation.
struct SleepDetailScreen: View {
    @ObservedObject var viewModel: SleepDetailScreenViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                ChartRangeSwitcher(selection: $viewModel.selectedRange)
                content
            }
            .padding(FieldLayout.screenInset)
        }
        .fieldPageBackground()
        .navigationTitle("Sleep")
        .task(id: viewModel.selectedRange) {
            await viewModel.load()
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.selectedRange == .day {
            dayView
        } else {
            historyView
        }
    }

    @ViewBuilder
    private var dayView: some View {
        if
            let session = viewModel.series?.latestSleepSession,
            let events = viewModel.series?.sleepStageEvents,
            !events.isEmpty
        {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                HeroMetric(
                    label: String(localized: "Time Asleep"),
                    value: DurationFormatters.long(viewModel.totalAsleep(of: session)),
                    caption: viewModel.nightDateRange(session: session)
                )
                stagesSection(session: session)
            }
        } else {
            placeholderText
        }
    }

    /// Sleep stages section: the connected stages chart with the adaptive
    /// time grid and pinned stage labels, plus a caption with the tapped
    /// segment's stage and time range. No card surface. The night window is
    /// clamped so end is never before start: a persisted session with an
    /// inverted date range would otherwise trap the chart's x-scale
    /// ClosedRange.
    private func stagesSection(session: MyDayStatsSnapshot.SleepSession) -> some View {
        let nightStart = session.startDate
        let nightEnd = max(session.endDate ?? session.startDate.addingTimeInterval(8 * 60 * 60), nightStart)
        return VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
            SleepStagesChart(
                segments: viewModel.stageSegments(nightStart: nightStart, nightEnd: nightEnd),
                nightStart: nightStart,
                nightEnd: nightEnd,
                selectedSegment: $viewModel.selectedSegment
            )
            Text(String(localized: "Pinch to zoom, horizontal drag to scroll, double-tap to reset."))
                .font(FieldType.caption)
                .foregroundStyle(FieldPalette.labelSecondary)
            if let segment = viewModel.selectedSegment {
                Text(viewModel.segmentCaption(segment))
                    .font(FieldType.caption)
                    .foregroundStyle(FieldPalette.labelSecondary)
            }
        }
    }

    // MARK: - WEEK / MONTH / YEAR

    @ViewBuilder
    private var historyView: some View {
        let sessions = viewModel.series?.sleepSessions ?? []
        if sessions.isEmpty {
            placeholderText
        } else {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                averagesGrid(sessions: sessions)
                dateRangeLabel(sessions: sessions)
                stackedBarsSection(bars: viewModel.sleepBars(sessions: sessions))
                stageAveragesRows(sessions: sessions)
            }
        }
    }

    /// Average time in bed / asleep over the visible range, as a two-column
    /// metrics grid.
    private func averagesGrid(sessions: [MyDayStatsSnapshot.SleepSession]) -> some View {
        MetricsGrid(cells: [
            MetricsGrid.MetricCell(
                label: String(localized: "Avg. Time in Bed"),
                value: DurationFormatters.long(viewModel.averageInBed(sessions: sessions))
            ),
            MetricsGrid.MetricCell(
                label: String(localized: "Avg. Time Asleep"),
                value: DurationFormatters.long(viewModel.averageAsleep(sessions: sessions))
            ),
        ])
    }

    @ViewBuilder
    private func dateRangeLabel(sessions: [MyDayStatsSnapshot.SleepSession]) -> some View {
        if let label = viewModel.dateRangeText(sessions: sessions) {
            Text(label)
                .font(FieldType.caption)
                .foregroundStyle(FieldPalette.labelSecondary)
        }
    }

    /// One stacked bar per entry, with day/month labels and tap
    /// annotations showing the entry's stage durations. Segments use the
    /// same per-stage gradients as the DAY stages chart, with rounded
    /// outer caps. No card surface.
    private func stackedBarsSection(bars: [SleepBar]) -> some View {
        let maxTotal = bars.map(\.total).max() ?? 1
        return VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
            ForEach(bars) { bar in
                HStack(spacing: FieldLayout.spacing8) {
                    Text(bar.label)
                        .font(FieldType.caption)
                        .foregroundStyle(FieldPalette.labelSecondary)
                        .frame(width: 34, alignment: .leading)
                    GeometryReader { geometry in
                        HStack(spacing: 0) {
                            ForEach(segments(for: bar, maxTotal: maxTotal)) { segment in
                                Rectangle()
                                    .fill(segment.gradient)
                                    .frame(width: segment.width * geometry.size.width)
                            }
                        }
                    }
                    .frame(height: 14)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    viewModel.selectedBar = bar
                }
            }
            if let bar = viewModel.selectedBar {
                Text(viewModel.barCaption(bar))
                    .font(FieldType.caption)
                    .foregroundStyle(FieldPalette.labelSecondary)
            }
            legendRow
        }
    }

    private func segments(for bar: SleepBar, maxTotal: TimeInterval) -> [BarSegment] {
        [
            ("awake", bar.awake),
            ("rem", bar.rem),
            ("light", bar.light),
            ("deep", bar.deep),
        ]
        .map { stage, duration in
            BarSegment(
                id: stage,
                gradient: SleepStageStyle.gradient(for: stage),
                width: CGFloat(duration / maxTotal)
            )
        }
    }

    private var legendRow: some View {
        HStack(spacing: FieldLayout.spacing12) {
            ForEach(lanes) { lane in
                HStack(spacing: FieldLayout.spacing4) {
                    Circle()
                        .fill(lane.color)
                        .frame(width: 8, height: 8)
                    Text(lane.title)
                        .font(FieldType.caption)
                        .foregroundStyle(FieldPalette.labelSecondary)
                }
            }
        }
    }

    /// Average stage durations over the visible range, as metric rows.
    private func stageAveragesRows(sessions: [MyDayStatsSnapshot.SleepSession]) -> some View {
        let averages = viewModel.stageAverages(sessions: sessions)
        return VStack(alignment: .leading, spacing: 0) {
            MetricRow(
                title: String(localized: "Average Awake"),
                value: DurationFormatters.long(averages.awake),
                showsDivider: true
            )
            MetricRow(
                title: String(localized: "Average REM"),
                value: DurationFormatters.long(averages.rem),
                showsDivider: true
            )
            MetricRow(
                title: String(localized: "Average Core"),
                value: DurationFormatters.long(averages.core),
                showsDivider: true
            )
            MetricRow(
                title: String(localized: "Average Deep"),
                value: DurationFormatters.long(averages.deep)
            )
        }
    }

    // MARK: - Shared

    private var lanes: [Lane] {
        [
            Lane(stage: "awake", title: viewModel.stageTitle(for: "awake"), color: FieldPalette.labelSecondary),
            Lane(stage: "rem", title: viewModel.stageTitle(for: "rem"), color: FieldPalette.teal),
            Lane(stage: "light", title: viewModel.stageTitle(for: "light"), color: FieldPalette.garminBlue),
            Lane(stage: "deep", title: viewModel.stageTitle(for: "deep"), color: FieldPalette.indigo),
        ]
    }

    private var placeholderText: some View {
        Text("No synced data for this period")
            .font(FieldType.body)
            .foregroundStyle(FieldPalette.labelSecondary)
    }

    // MARK: - Nested types

    private struct Lane: Identifiable {
        let stage: String
        let title: String
        let color: Color

        var id: String { stage }
    }

    private struct BarSegment: Identifiable {
        let id: String
        let gradient: LinearGradient
        /// Fraction of the full row width.
        let width: CGFloat
    }
}
