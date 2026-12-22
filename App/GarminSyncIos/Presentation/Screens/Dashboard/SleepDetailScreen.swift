import SwiftUI

/// Apple Health-style sleep detail: a D/W/M/Y range switcher (superseding
/// the D/W/M/6M control). The DAY view shows a TIME ASLEEP header and a
/// taller-lane hypnogram with Awake / REM / Core (the persisted "light")
/// stage / Deep lanes, hour gridlines and labels, and tap inspection on
/// stage blocks (caption shows the stage and its time range). The WEEK and
/// MONTH views show average time in bed / asleep, one labeled stacked stage
/// bar per day with tap annotations, and a stage-averages list. The YEAR
/// view shows 12 monthly stacked stage bars plus the stage-averages list.
/// All content loads per range through the screen view model; empty ranges
/// show a "No synced data for this period" placeholder. The view keeps pure
/// presentation — layout, colors and chart rendering — while the view model
/// owns the hypnogram and aggregation derivation.
struct SleepDetailScreen: View {
    @ObservedObject var viewModel: SleepDetailScreenViewModel

    private let laneLabelWidth: CGFloat = 52
    private let laneHeight: CGFloat = 34

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                ChartRangeSwitcher(selection: $viewModel.selectedRange)
                content
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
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
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("TIME ASLEEP")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(DurationFormatters.long(viewModel.totalAsleep(of: session)))
                        .font(.title2.bold())
                    Text(viewModel.nightDateRange(session: session))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                hypnogramCard(session: session)
            }
        } else {
            placeholderCard
        }
    }

    /// Hypnogram card: horizontal Awake / REM / Core / Deep lanes with
    /// colored stage blocks over the night, hour gridlines and labels, and a
    /// caption with the tapped block's stage and time range.
    private func hypnogramCard(session: MyDayStatsSnapshot.SleepSession) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 6) {
                hypnogram(session: session)
                hourAxis(session: session)
                if let block = viewModel.selectedBlock {
                    Text(viewModel.blockCaption(block))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func hypnogram(session: MyDayStatsSnapshot.SleepSession) -> some View {
        let nightStart = session.startDate
        let nightEnd = session.endDate ?? session.startDate.addingTimeInterval(8 * 60 * 60)
        let span = max(nightEnd.timeIntervalSince(nightStart), 1)
        return GeometryReader { geometry in
            let timelineWidth = max(geometry.size.width - laneLabelWidth, 1)
            VStack(spacing: 6) {
                ForEach(lanes) { lane in
                    HStack(spacing: 4) {
                        Text(lane.title)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .frame(width: laneLabelWidth, alignment: .leading)
                        ZStack(alignment: .leading) {
                            ForEach(
                                viewModel.hourTicks(nightStart: nightStart, nightEnd: nightEnd),
                                id: \.self
                            ) { tick in
                                Rectangle()
                                    .fill(Color.primary.opacity(0.10))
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
                                                .strokeBorder(Color.primary, lineWidth: 1.5)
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
                            .font(.caption2)
                            .foregroundStyle(.secondary)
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
            placeholderCard
        } else {
            VStack(alignment: .leading, spacing: 16) {
                averagesHeader(sessions: sessions)
                dateRangeLabel(sessions: sessions)
                stackedBarsCard(bars: viewModel.sleepBars(sessions: sessions))
                stageAveragesCard(sessions: sessions)
            }
        }
    }

    private func averagesHeader(sessions: [MyDayStatsSnapshot.SleepSession]) -> some View {
        HStack(alignment: .top, spacing: 24) {
            averageColumn(
                title: "AVG. TIME IN BED",
                value: DurationFormatters.long(viewModel.averageInBed(sessions: sessions))
            )
            averageColumn(
                title: "AVG. TIME ASLEEP",
                value: DurationFormatters.long(viewModel.averageAsleep(sessions: sessions))
            )
        }
    }

    private func averageColumn(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.bold())
        }
    }

    @ViewBuilder
    private func dateRangeLabel(sessions: [MyDayStatsSnapshot.SleepSession]) -> some View {
        if let label = viewModel.dateRangeText(sessions: sessions) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    /// One stacked bar per entry, with day/month labels and tap
    /// annotations showing the entry's stage durations.
    private func stackedBarsCard(bars: [SleepBar]) -> some View {
        let maxTotal = bars.map(\.total).max() ?? 1
        return CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(bars) { bar in
                    HStack(spacing: 8) {
                        Text(bar.label)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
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
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                legendRow
            }
        }
    }

    private func segments(for bar: SleepBar, maxTotal: TimeInterval) -> [BarSegment] {
        [
            ("awake", Color.secondary, bar.awake),
            ("rem", Color(.systemTeal), bar.rem),
            ("light", Color(.systemBlue), bar.light),
            ("deep", Color(.systemIndigo), bar.deep),
        ]
        .map { stage, color, duration in
            BarSegment(id: stage, color: color, width: CGFloat(duration / maxTotal))
        }
    }

    private var legendRow: some View {
        HStack(spacing: 12) {
            ForEach(lanes) { lane in
                HStack(spacing: 4) {
                    Circle()
                        .fill(lane.color)
                        .frame(width: 8, height: 8)
                    Text(lane.title)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func stageAveragesCard(sessions: [MyDayStatsSnapshot.SleepSession]) -> some View {
        let averages = viewModel.stageAverages(sessions: sessions)
        return CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                averageRow(title: "Average Awake", value: DurationFormatters.long(averages.awake))
                averageRow(title: "Average REM", value: DurationFormatters.long(averages.rem))
                averageRow(title: "Average Core", value: DurationFormatters.long(averages.core))
                averageRow(title: "Average Deep", value: DurationFormatters.long(averages.deep))
            }
        }
    }

    private func averageRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.caption)
        }
    }

    // MARK: - Shared

    private var lanes: [Lane] {
        [
            Lane(stage: "awake", title: viewModel.stageTitle(for: "awake"), color: Color.secondary),
            Lane(stage: "rem", title: viewModel.stageTitle(for: "rem"), color: Color(.systemTeal)),
            Lane(stage: "light", title: viewModel.stageTitle(for: "light"), color: Color(.systemBlue)),
            Lane(stage: "deep", title: viewModel.stageTitle(for: "deep"), color: Color(.systemIndigo)),
        ]
    }

    private var placeholderCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text("Sleep")
                    .font(.headline)
                Text("No synced data for this period")
                    .foregroundStyle(.secondary)
            }
        }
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
