import SwiftUI

/// Apple Health-style sleep detail (D7): a D/W/M/6M segmented control.
/// The DAY view shows a TIME ASLEEP header and a hypnogram with Awake /
/// REM / Core (the persisted "light" stage) / Deep lanes with colored
/// stage blocks over the night timeline; the WEEK, MONTH and 6M views
/// show average time in bed / asleep, one stacked stage bar per day and
/// a stage-averages list. Pure view over the snapshot slice.
struct SleepDetailView: View {
    let sleep: MyDayStatsSnapshot.SleepStats

    @State private var selectedPeriod: Period = .day

    private let laneLabelWidth: CGFloat = 52
    private let laneHeight: CGFloat = 26

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                Picker("Period", selection: $selectedPeriod) {
                    ForEach(Period.allCases, id: \.self) { period in
                        Text(period.rawValue)
                            .tag(period)
                    }
                }
                .pickerStyle(.segmented)
                content
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Sleep")
    }

    @ViewBuilder
    private var content: some View {
        if selectedPeriod == .day {
            dayView
        } else {
            historyView(period: selectedPeriod)
        }
    }

    @ViewBuilder
    private var dayView: some View {
        if let session = sleep.session {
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
    /// colored stage blocks over the night, plus hour gridlines and labels.
    private func hypnogramCard(session: MyDayStatsSnapshot.SleepSession) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 6) {
                hypnogram(session: session)
                hourAxis(session: session)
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
        sleep.stageEvents
            .filter { $0.stage == stage }
            .map { event in
                let x = event.startDate.timeIntervalSince(nightStart) / span * width
                let blockWidth = event.endDate.timeIntervalSince(event.startDate) / span * width
                return StageBlock(id: event.startDate, x: x, width: blockWidth)
            }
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

    // MARK: - WEEK / MONTH / 6M

    @ViewBuilder
    private func historyView(period: Period) -> some View {
        let sessions = sessions(for: period)
        if sessions.isEmpty {
            placeholderCard
        } else {
            VStack(alignment: .leading, spacing: 16) {
                averagesHeader(sessions: sessions)
                dateRangeLabel(sessions: sessions)
                stackedBarsCard(sessions: sessions)
                stageAveragesCard(sessions: sessions)
            }
        }
    }

    /// Sessions within the period, anchored on today.
    private func sessions(for period: Period) -> [MyDayStatsSnapshot.SleepSession] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let start: Date
        switch period {
        case .day:
            start = today
        case .week:
            start = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        case .month:
            start = calendar.date(byAdding: .day, value: -29, to: today) ?? today
        case .sixMonths:
            start = calendar.date(byAdding: .month, value: -6, to: today) ?? today
        }
        return sleep.recentSessions.filter { $0.startDate >= start }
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

    /// One stacked stage bar per day, built from the session durations.
    private func stackedBarsCard(sessions: [MyDayStatsSnapshot.SleepSession]) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(stackedBars(sessions: sessions)) { bar in
                    HStack(spacing: 8) {
                        Text(bar.dayLabel)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .frame(width: 34, alignment: .leading)
                        GeometryReader { geometry in
                            HStack(spacing: 0) {
                                ForEach(bar.segments) { segment in
                                    Rectangle()
                                        .fill(segment.color)
                                        .frame(width: segment.width * geometry.size.width)
                                }
                            }
                        }
                        .frame(height: 14)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                }
                legendRow
            }
        }
    }

    private func stackedBars(sessions: [MyDayStatsSnapshot.SleepSession]) -> [StackedBar] {
        let maxTotal = sessions.map { inBedDuration($0) }.max() ?? 1
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"
        return sessions.map { session in
            let segments: [BarSegment] = [
                ("awake", Color.secondary, session.awakeDuration),
                ("rem", Color(.systemTeal), session.remDuration),
                ("light", Color(.systemBlue), session.lightDuration),
                ("deep", Color(.systemIndigo), session.deepDuration),
            ]
            .map { stage, color, duration in
                BarSegment(id: stage, color: color, width: CGFloat(duration / maxTotal))
            }
            return StackedBar(
                id: session.startDate,
                dayLabel: formatter.string(from: session.startDate),
                segments: segments
            )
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

    private var placeholderCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text("Sleep")
                    .font(.headline)
                Text("No synced data yet")
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Nested types

    private enum Period: String, CaseIterable {
        case day = "D"
        case week = "W"
        case month = "M"
        case sixMonths = "6M"
    }

    private struct Lane: Identifiable {
        let stage: String
        let title: String
        let color: Color

        var id: String { stage }
    }

    private struct StageBlock: Identifiable {
        let id: Date
        let x: CGFloat
        let width: CGFloat
    }

    private struct StackedBar: Identifiable {
        let id: Date
        let dayLabel: String
        let segments: [BarSegment]
    }

    private struct BarSegment: Identifiable {
        let id: String
        let color: Color
        /// Fraction of the full row width.
        let width: CGFloat
    }
}
