import SwiftUI

/// Apple Health-style sleep detail, restyled for the Field Instrument
/// redesign: a D/W/M/Y range switcher. The DAY view shows a time-asleep hero
/// metric and an unboxed hypnogram with Awake / REM / Core (the persisted
/// "light") stage / Deep lanes, hour gridlines and labels, and tap
/// inspection on stage blocks (caption shows the stage and its time range).
/// The WEEK, MONTH and YEAR views show average time in bed / asleep in a
/// metrics grid, one labeled stacked stage bar per day with tap annotations,
/// and the stage averages as metric rows. The YEAR view aggregates the
/// sessions into 12 monthly stacked bars. All content loads per range
/// through the screen view model; empty ranges show bare placeholder text.
/// The view keeps pure presentation — layout, colors and chart rendering —
/// while the view model owns the hypnogram and aggregation derivation.
struct SleepDetailScreen: View {
    @ObservedObject var viewModel: SleepDetailScreenViewModel

    private let laneLabelWidth: CGFloat = 52
    private let laneHeight: CGFloat = 34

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
        if let session = viewModel.series?.latestSleepSession {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                HeroMetric(
                    label: String(localized: "Time Asleep"),
                    value: DurationFormatters.long(viewModel.totalAsleep(of: session)),
                    caption: viewModel.nightDateRange(session: session)
                )
                hypnogramSection(session: session)
            }
        } else {
            placeholderText
        }
    }

    /// Hypnogram section: horizontal Awake / REM / Core / Deep lanes with
    /// colored stage blocks over the night, hour gridlines and labels, and a
    /// caption with the tapped block's stage and time range. No card surface.
    private func hypnogramSection(session: MyDayStatsSnapshot.SleepSession) -> some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
            hypnogram(session: session)
            hourAxis(session: session)
            if let block = viewModel.selectedBlock {
                Text(viewModel.blockCaption(block))
                    .font(FieldType.caption)
                    .foregroundStyle(FieldPalette.labelSecondary)
            }
        }
    }

    private func hypnogram(session: MyDayStatsSnapshot.SleepSession) -> some View {
        let nightStart = session.startDate
        let nightEnd = session.endDate ?? session.startDate.addingTimeInterval(8 * 60 * 60)
        let span = max(nightEnd.timeIntervalSince(nightStart), 1)
        return GeometryReader { geometry in
            let timelineWidth = max(geometry.size.width - laneLabelWidth, 1)
            VStack(spacing: FieldLayout.spacing8) {
                ForEach(lanes) { lane in
                    HStack(spacing: FieldLayout.spacing4) {
                        Text(lane.title)
                            .font(FieldType.caption)
                            .foregroundStyle(FieldPalette.labelSecondary)
                            .frame(width: laneLabelWidth, alignment: .leading)
                        ZStack(alignment: .leading) {
                            ForEach(
                                viewModel.hourTicks(nightStart: nightStart, nightEnd: nightEnd),
                                id: \.self
                            ) { tick in
                                Rectangle()
                                    .fill(FieldPalette.labelSecondary.opacity(0.2))
                                    .frame(width: 1, height: laneHeight)
                                    .offset(
                                        x: viewModel
                                            .xFraction(of: tick, nightStart: nightStart, span: span) * timelineWidth
                                    )
                            }
                            ForEach(
                                viewModel.blocks(
                                    for: lane.stage,
                                    nightStart: nightStart,
                                    span: span,
                                    width: timelineWidth
                                )
                            ) { block in
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(lane.color)
                                    .frame(width: max(block.width, 2), height: laneHeight - 6)
                                    .offset(x: block.x)
                                    .overlay {
                                        if viewModel.selectedBlock?.id == block.id {
                                            RoundedRectangle(cornerRadius: 3)
                                                .strokeBorder(FieldPalette.labelPrimary, lineWidth: 1.5)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        viewModel.selectedBlock = block
                                    }
                            }
                        }
                        .frame(width: timelineWidth, height: laneHeight)
                        .clipShape(Rectangle())
                    }
                }
            }
        }
        .frame(height: CGFloat(lanes.count) * laneHeight + 12)
    }

    private func hourAxis(session: MyDayStatsSnapshot.SleepSession) -> some View {
        let nightStart = session.startDate
        let nightEnd = session.endDate ?? session.startDate.addingTimeInterval(8 * 60 * 60)
        let span = max(nightEnd.timeIntervalSince(nightStart), 1)
        return GeometryReader { geometry in
            let timelineWidth = max(geometry.size.width - laneLabelWidth, 1)
            HStack(spacing: 0) {
                Spacer()
                    .frame(width: laneLabelWidth)
                ZStack(alignment: .leading) {
                    ForEach(viewModel.hourTicks(nightStart: nightStart, nightEnd: nightEnd), id: \.self) { tick in
                        Text(DateFormatters.hourTickLabel(tick))
                            .font(FieldType.caption)
                            .foregroundStyle(FieldPalette.labelSecondary)
                            .offset(
                                x: viewModel
                                    .xFraction(of: tick, nightStart: nightStart, span: span) * timelineWidth - 14
                            )
                    }
                }
                .frame(width: timelineWidth, alignment: .leading)
            }
        }
        .frame(height: 16)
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
    /// annotations showing the entry's stage durations. No card surface.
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
                                    .fill(segment.color)
                                    .frame(width: segment.width * geometry.size.width)
                            }
                        }
                    }
                    .frame(height: 14)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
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
            ("awake", FieldPalette.labelSecondary, bar.awake),
            ("rem", FieldPalette.teal, bar.rem),
            ("light", FieldPalette.garminBlue, bar.light),
            ("deep", FieldPalette.indigo, bar.deep),
        ]
        .map { stage, color, duration in
            BarSegment(id: stage, color: color, width: CGFloat(duration / maxTotal))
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
        let color: Color
        /// Fraction of the full row width.
        let width: CGFloat
    }
}
