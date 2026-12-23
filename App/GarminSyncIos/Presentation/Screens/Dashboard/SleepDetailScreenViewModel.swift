import Foundation
import SwiftUI

/// Stage block of the hypnogram, positioned along the night timeline.
struct StageBlock: Identifiable {
    let event: MyDayStatsSnapshot.SleepStageEvent
    let x: CGFloat
    let width: CGFloat

    var id: Date { event.startDate }
}

/// One stacked bar: a day (week/month) or calendar month (year) bucket
/// with its summed stage durations.
struct SleepBar: Identifiable {
    let id: Date
    let label: String
    let deep: TimeInterval
    let light: TimeInterval
    let rem: TimeInterval
    let awake: TimeInterval

    var total: TimeInterval { deep + light + rem + awake }
}

/// Average stage durations over a set of sleep sessions.
struct SleepStageAverages {
    let awake: TimeInterval
    let rem: TimeInterval
    let core: TimeInterval
    let deep: TimeInterval
}

@MainActor
final class SleepDetailScreenViewModel: ObservableObject {
    @Published var selectedRange: GraphRange = .day
    @Published var series: GraphSeriesSnapshot?
    @Published var selectedBlock: StageBlock?
    @Published var selectedBar: SleepBar?
    /// The device whose persisted data this screen renders: the connected
    /// watch, or the last known device while disconnected.
    @Published var dataDeviceId: String?

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    /// Structured subscription to the data-device stream; cancelled with
    /// the view model.
    private var stateTask: Task<Void, Never>?
    private var hasLoaded = false

    init(
        stateUseCase: DashboardStateUseCaseProtocol,
        graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.graphSeriesUseCase = graphSeriesUseCase
        let state = stateUseCase.execute()
        stateTask = Task { [weak self] in
            for await value in state.dataDeviceId {
                guard let self else { break }
                guard self.dataDeviceId != value else { continue }
                self.dataDeviceId = value
                if self.hasLoaded {
                    await self.load()
                }
            }
        }
    }

    /// Loads the sleep series for the selected range. The heavy aggregation
    /// runs in a `@concurrent` task so it never occupies the Main actor.
    func load() async {
        hasLoaded = true
        selectedBlock = nil
        selectedBar = nil
        guard let deviceId = dataDeviceId else {
            series = nil
            return
        }
        let range = selectedRange
        let graphSeries = graphSeriesUseCase
        series = await Task { @concurrent in
            await graphSeries.execute(
                deviceId: deviceId,
                metric: .sleep,
                range: range,
                now: Date()
            )
        }.value
    }

    // MARK: - Hypnogram derivation

    private var stageEvents: [MyDayStatsSnapshot.SleepStageEvent] {
        series?.sleepStageEvents ?? []
    }

    /// Stage blocks of one lane, positioned along the night timeline.
    func blocks(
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

    /// Hour boundaries within the night, for gridlines and labels.
    func hourTicks(nightStart: Date, nightEnd: Date) -> [Date] {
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

    func xFraction(of date: Date, nightStart: Date, span: TimeInterval) -> CGFloat {
        CGFloat(date.timeIntervalSince(nightStart) / span)
    }

    /// Display title of a hypnogram stage ("awake", "rem", "light", "deep").
    func stageTitle(for stage: String) -> String {
        switch stage {
        case "awake":
            return String(localized: "Awake")
        case "rem":
            return String(localized: "REM")
        case "light":
            return String(localized: "Core")
        case "deep":
            return String(localized: "Deep")
        default:
            return stage
        }
    }

    /// Caption of a tapped hypnogram block: stage and its time range.
    func blockCaption(_ block: StageBlock) -> String {
        let stage = stageTitle(for: block.event.stage)
        let start = DateFormatters.timeOfDay(block.event.startDate)
        let end = DateFormatters.timeOfDay(block.event.endDate)
        return "\(stage) · \(start) – \(end)"
    }

    // MARK: - WEEK / MONTH / YEAR

    /// One stacked bar per day (week/month) or per calendar month (year,
    /// 12 bars with the sessions aggregated per month).
    func sleepBars(sessions: [MyDayStatsSnapshot.SleepSession]) -> [SleepBar] {
        if selectedRange == .year {
            return monthlyBars(sessions: sessions)
        }
        let calendar = Calendar.current
        return sessions.map { session in
            SleepBar(
                id: calendar.startOfDay(for: session.startDate),
                label: DateFormatters.weekdayLabel(session.startDate),
                deep: session.deepDuration,
                light: session.lightDuration,
                rem: session.remDuration,
                awake: session.awakeDuration
            )
        }
    }

    /// Aggregates the sessions per calendar month for the year range.
    func monthlyBars(sessions: [MyDayStatsSnapshot.SleepSession]) -> [SleepBar] {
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
        return deep.keys.sorted().map { month in
            SleepBar(
                id: month,
                label: DateFormatters.monthLabel(month),
                deep: deep[month] ?? 0,
                light: light[month] ?? 0,
                rem: rem[month] ?? 0,
                awake: awake[month] ?? 0
            )
        }
    }

    /// Caption of a tapped stacked bar: the day or month and its stage
    /// durations.
    func barCaption(_ bar: SleepBar) -> String {
        let dateText = selectedRange == .year
            ? DateFormatters.barCaptionMonth(bar.id)
            : DateFormatters.barCaptionDay(bar.id)
        let parts = [
            "\(String(localized: "deep")) \(DurationFormatters.detailed(bar.deep))",
            "\(String(localized: "light")) \(DurationFormatters.detailed(bar.light))",
            "\(String(localized: "rem")) \(DurationFormatters.detailed(bar.rem))",
            "\(String(localized: "awake")) \(DurationFormatters.detailed(bar.awake))",
        ]
        return "\(dateText) · \(parts.joined(separator: " · "))"
    }

    // MARK: - Averages

    func averageInBed(sessions: [MyDayStatsSnapshot.SleepSession]) -> TimeInterval {
        let count = Double(max(sessions.count, 1))
        return sessions.reduce(0.0) { $0 + inBedDuration($1) } / count
    }

    func averageAsleep(sessions: [MyDayStatsSnapshot.SleepSession]) -> TimeInterval {
        let count = Double(max(sessions.count, 1))
        return sessions.reduce(0.0) { $0 + asleepDuration($1) } / count
    }

    func stageAverages(sessions: [MyDayStatsSnapshot.SleepSession]) -> SleepStageAverages {
        let count = Double(max(sessions.count, 1))
        return SleepStageAverages(
            awake: sessions.reduce(0.0) { $0 + $1.awakeDuration } / count,
            rem: sessions.reduce(0.0) { $0 + $1.remDuration } / count,
            core: sessions.reduce(0.0) { $0 + $1.lightDuration } / count,
            deep: sessions.reduce(0.0) { $0 + $1.deepDuration } / count
        )
    }

    // MARK: - Shared

    func inBedDuration(_ session: MyDayStatsSnapshot.SleepSession) -> TimeInterval {
        if let endDate = session.endDate {
            return endDate.timeIntervalSince(session.startDate)
        }
        return session.deepDuration + session.lightDuration + session.remDuration + session.awakeDuration
    }

    func asleepDuration(_ session: MyDayStatsSnapshot.SleepSession) -> TimeInterval {
        session.deepDuration + session.lightDuration + session.remDuration
    }

    func totalAsleep(of session: MyDayStatsSnapshot.SleepSession) -> TimeInterval {
        asleepDuration(session)
    }

    func nightDateRange(session: MyDayStatsSnapshot.SleepSession) -> String {
        DateFormatters.nightRange(start: session.startDate, end: session.endDate)
    }

    func dateRangeText(sessions: [MyDayStatsSnapshot.SleepSession]) -> String? {
        guard let first = sessions.first, let last = sessions.last else { return nil }
        return DateFormatters.rangeLabel(first: first.startDate, last: last.startDate)
    }
}
