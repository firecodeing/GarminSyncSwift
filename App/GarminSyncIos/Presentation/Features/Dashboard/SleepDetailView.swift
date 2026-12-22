import SwiftUI

/// Apple Health-style sleep detail: a D/W/M/Y range switcher (superseding
/// the D/W/M/6M control). The DAY view shows a TIME ASLEEP header and a
/// taller-lane hypnogram with Awake / REM / Core (the persisted "light"
/// stage) / Deep lanes, hour gridlines and labels, and tap inspection on
/// stage blocks (caption shows the stage and its time range). The WEEK and
/// MONTH views show average time in bed / asleep, one labeled stacked stage
/// bar per day with tap annotations, and a stage-averages list. The YEAR
/// view shows 12 monthly stacked stage bars plus the stage-averages list.
/// All content loads per range through the injected loader; empty ranges
/// show a "No synced data for this period" placeholder.
struct SleepDetailView: View {
    let loadSeries: GraphSeriesLoader

    @State private var selectedRange: GraphRange = .day
    @State private var series: GraphSeriesSnapshot?
    @State private var selectedBlock: StageBlock?
    @State private var selectedBar: SleepBar?

    private let laneLabelWidth: CGFloat = 52
    private let laneHeight: CGFloat = 34

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                ChartRangeSwitcher(selection: $selectedRange)
                content
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Sleep")
        .task(id: selectedRange) {
            selectedBlock = nil
            selectedBar = nil
            series = await loadSeries(.sleep, selectedRange, Date())
        }
    }

    @ViewBuilder
    private var content: some View {
        if selectedRange == .day {
            dayView
        } else {
            historyView
        }
    }

    @ViewBuilder
    private var dayView: some View {
        if let session = series?.latestSleepSession {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("TIME ASLEEP")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(formatDurationLong(totalAsleep(of: session)))
                        .font(.title2.bold())
                    Text(nightDateRange(session: session))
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
                if let block = selectedBlock {
                    Text(blockCaption(block))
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
                            ForEach(hourTicks(nightStart: nightStart, nightEnd: nightEnd), id: \.self) { tick in
                                Rectangle()
                                    .fill(Color.primary.opacity(0.10))
                                    .frame(width: 1, height: laneHeight)
                                    .offset(
                                        x: xFraction(of: tick, nightStart: nightStart, span: span) * timelineWidth
                                    )
                            }
                            ForEach(
                                blocks(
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
                                        if selectedBlock?.id == block.id {
                                            RoundedRectangle(cornerRadius: 3)
                                                .strokeBorder(Color.primary, lineWidth: 1.5)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        selectedBlock = block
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

    /// Stage blocks of one lane, positioned along the night timeline.
    private func blocks(
        for stage: String,
        nightStart: Date,
        span: TimeInterval,
        width: CGFloat
    ) -> [StageBlock] {
        stageEvents
            .filter { $0.stage == stage }
            .map { event in
                let x = event.startDate.timeIntervalSince(nightStart) / span * width
                let blockWidth = event.endDate.timeIntervalSince(event.startDate) / span * width
                return StageBlock(event: event, x: x, width: blockWidth)
            }
    }

    /// Caption of a tapped hypnogram block: stage and its time range.
    private func blockCaption(_ block: StageBlock) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let stage = lanes.first { $0.stage == block.event.stage }?.title ?? block.event.stage
        let start = formatter.string(from: block.event.startDate)
        let end = formatter.string(from: block.event.endDate)
        return "\(stage) · \(start) – \(end)"
    }

    private func hourAxis(session: MyDayStatsSnapshot.SleepSession) -> some View {
        let nightStart = session.startDate
        let nightEnd = session.endDate ?? session.startDate.addingTimeInterval(8 * 60 * 60)
        let span = max(nightEnd.timeIntervalSince(nightStart), 1)
        let formatter = DateFormatter()
        formatter.dateFormat = "h a"
        return GeometryReader { geometry in
            let timelineWidth = max(geometry.size.width - laneLabelWidth, 1)
            HStack(spacing: 0) {
                Spacer()
                    .frame(width: laneLabelWidth)
                ZStack(alignment: .leading) {
                    ForEach(hourTicks(nightStart: nightStart, nightEnd: nightEnd), id: \.self) { tick in
                        Text(formatter.string(from: tick))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .offset(
                                x: xFraction(of: tick, nightStart: nightStart, span: span) * timelineWidth - 14
                            )
                    }
                }
                .frame(width: timelineWidth, alignment: .leading)
            }
        }
        .frame(height: 16)
    }

    /// Hour boundaries within the night, for gridlines and labels.
    private func hourTicks(nightStart: Date, nightEnd: Date) -> [Date] {
        let calendar = Calendar.current
        var ticks: [Date] = []
        let components = calendar.dateComponents([.year, .month, .day, .hour], from: nightStart)
        let firstHour = calendar.date(from: components) ?? nightStart
        if firstHour >= nightStart {
            ticks.append(firstHour)
        }
        var tick = firstHour
        while true {
            guard let next = calendar.date(byAdding: .hour, value: 1, to: tick) else { break }
            if next > nightEnd { break }
            ticks.append(next)
            tick = next
        }
        return ticks
    }

    private func xFraction(of date: Date, nightStart: Date, span: TimeInterval) -> CGFloat {
        CGFloat(date.timeIntervalSince(nightStart) / span)
    }

    // MARK: - WEEK / MONTH / YEAR

    @ViewBuilder
    private var historyView: some View {
        let sessions = series?.sleepSessions ?? []
        if sessions.isEmpty {
            placeholderCard
        } else {
            VStack(alignment: .leading, spacing: 16) {
                averagesHeader(sessions: sessions)
                dateRangeLabel(sessions: sessions)
                stackedBarsCard(bars: sleepBars(sessions: sessions))
                stageAveragesCard(sessions: sessions)
            }
        }
    }

    private func averagesHeader(sessions: [MyDayStatsSnapshot.SleepSession]) -> some View {
        let count = Double(max(sessions.count, 1))
        let avgInBed = sessions.reduce(0.0) { $0 + inBedDuration($1) } / count
        let avgAsleep = sessions.reduce(0.0) { $0 + asleepDuration($1) } / count
        return HStack(alignment: .top, spacing: 24) {
            averageColumn(title: "AVG. TIME IN BED", value: formatDurationLong(avgInBed))
            averageColumn(title: "AVG. TIME ASLEEP", value: formatDurationLong(avgAsleep))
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
        if let label = dateRangeText(sessions: sessions) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func dateRangeText(sessions: [MyDayStatsSnapshot.SleepSession]) -> String? {
        guard let first = sessions.first, let last = sessions.last else { return nil }
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return "\(formatter.string(from: first.startDate)) – \(formatter.string(from: last.startDate))"
    }

    /// One stacked bar per day (week/month) or per calendar month (year,
    /// 12 bars with the sessions aggregated per month).
    private func sleepBars(sessions: [MyDayStatsSnapshot.SleepSession]) -> [SleepBar] {
        if selectedRange == .year {
            return monthlyBars(sessions: sessions)
        }
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"
        return sessions.map { session in
            SleepBar(
                id: calendar.startOfDay(for: session.startDate),
                label: formatter.string(from: session.startDate),
                deep: session.deepDuration,
                light: session.lightDuration,
                rem: session.remDuration,
                awake: session.awakeDuration
            )
        }
    }

    /// Aggregates the sessions per calendar month for the year range.
    private func monthlyBars(sessions: [MyDayStatsSnapshot.SleepSession]) -> [SleepBar] {
        let calendar = Calendar.current
        var deep: [Date: TimeInterval] = [:]
        var light: [Date: TimeInterval] = [:]
        var rem: [Date: TimeInterval] = [:]
        var awake: [Date: TimeInterval] = [:]
        for session in sessions {
            let components = calendar.dateComponents([.year, .month], from: session.startDate)
            guard let month = calendar.date(from: components) else { continue }
            deep[month, default: 0] += session.deepDuration
            light[month, default: 0] += session.lightDuration
            rem[month, default: 0] += session.remDuration
            awake[month, default: 0] += session.awakeDuration
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM"
        return deep.keys.sorted().map { month in
            SleepBar(
                id: month,
                label: formatter.string(from: month),
                deep: deep[month] ?? 0,
                light: light[month] ?? 0,
                rem: rem[month] ?? 0,
                awake: awake[month] ?? 0
            )
        }
    }

    /// One stacked stage bar per entry, with day/month labels and tap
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
                        selectedBar = bar
                    }
                }
                if let bar = selectedBar {
                    Text(barCaption(bar))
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

    /// Caption of a tapped stacked bar: the day or month and its stage
    /// durations.
    private func barCaption(_ bar: SleepBar) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = selectedRange == .year ? "MMMM yyyy" : "EEEE, MMM d"
        let parts = [
            "deep \(formatDuration(bar.deep))",
            "light \(formatDuration(bar.light))",
            "rem \(formatDuration(bar.rem))",
            "awake \(formatDuration(bar.awake))",
        ]
        return "\(formatter.string(from: bar.id)) · \(parts.joined(separator: " · "))"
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
        let count = Double(max(sessions.count, 1))
        let avgAwake = sessions.reduce(0.0) { $0 + $1.awakeDuration } / count
        let avgRem = sessions.reduce(0.0) { $0 + $1.remDuration } / count
        let avgCore = sessions.reduce(0.0) { $0 + $1.lightDuration } / count
        let avgDeep = sessions.reduce(0.0) { $0 + $1.deepDuration } / count
        return CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                averageRow(title: "Average Awake", value: formatDurationLong(avgAwake))
                averageRow(title: "Average REM", value: formatDurationLong(avgRem))
                averageRow(title: "Average Core", value: formatDurationLong(avgCore))
                averageRow(title: "Average Deep", value: formatDurationLong(avgDeep))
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

    private var stageEvents: [MyDayStatsSnapshot.SleepStageEvent] {
        series?.sleepStageEvents ?? []
    }

    private var lanes: [Lane] {
        [
            Lane(stage: "awake", title: "Awake", color: Color.secondary),
            Lane(stage: "rem", title: "REM", color: Color(.systemTeal)),
            Lane(stage: "light", title: "Core", color: Color(.systemBlue)),
            Lane(stage: "deep", title: "Deep", color: Color(.systemIndigo)),
        ]
    }

    private func inBedDuration(_ session: MyDayStatsSnapshot.SleepSession) -> TimeInterval {
        if let endDate = session.endDate {
            return endDate.timeIntervalSince(session.startDate)
        }
        return session.deepDuration + session.lightDuration + session.remDuration + session.awakeDuration
    }

    private func asleepDuration(_ session: MyDayStatsSnapshot.SleepSession) -> TimeInterval {
        session.deepDuration + session.lightDuration + session.remDuration
    }

    private func totalAsleep(of session: MyDayStatsSnapshot.SleepSession) -> TimeInterval {
        asleepDuration(session)
    }

    private func nightDateRange(session: MyDayStatsSnapshot.SleepSession) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, MMM d"
        let start = formatter.string(from: session.startDate)
        guard let endDate = session.endDate else { return start }
        return "\(start) – \(formatter.string(from: endDate))"
    }

    /// "7 hr 33 min" style duration.
    private func formatDurationLong(_ interval: TimeInterval) -> String {
        let totalMinutes = Int((interval / 60).rounded())
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return "\(hours) hr \(minutes) min"
        }
        return "\(minutes) min"
    }

    /// "1h 05m" style duration.
    private func formatDuration(_ interval: TimeInterval) -> String {
        let totalMinutes = Int((interval / 60).rounded())
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return String(format: "%dh %02dm", hours, minutes)
        }
        return "\(minutes)m"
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

    private struct StageBlock: Identifiable {
        let event: MyDayStatsSnapshot.SleepStageEvent
        let x: CGFloat
        let width: CGFloat

        var id: Date { event.startDate }
    }

    /// One stacked bar: a day (week/month) or calendar month (year) bucket
    /// with its summed stage durations.
    private struct SleepBar: Identifiable {
        let id: Date
        let label: String
        let deep: TimeInterval
        let light: TimeInterval
        let rem: TimeInterval
        let awake: TimeInterval

        var total: TimeInterval { deep + light + rem + awake }
    }

    private struct BarSegment: Identifiable {
        let id: String
        let color: Color
        /// Fraction of the full row width.
        let width: CGFloat
    }
}
