import Domain
import Foundation
import SwiftUI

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

/// One stage of the selected night's distribution: its summed duration
/// from the night's stage events and its share of the night's total.
struct SleepStageDistribution: Equatable {
    let stage: SleepStageStripView.Stage
    let duration: TimeInterval
    /// The share of the night's stage total, 0...1.
    let share: Double
}

@MainActor
public final class SleepDetailScreenViewModel: ObservableObject {
    @Published var selectedRange: GraphRange = .day
    /// The selected night, defaulting to last night (the "today"
    /// context for sleep). Navigation clamps it to the 6-month window.
    @Published var selectedDate = Date()
    @Published var series: GraphSeriesSnapshot?
    /// The session of the selected date — the night in progress at its
    /// midnight — or nil when the night has no synced session.
    @Published var nightSession: MyDayStatsSnapshot.SleepSession?
    /// Stage events of the selected night, ascending by start date.
    @Published var nightStageEvents: [MyDayStatsSnapshot.SleepStageEvent] = []
    /// Sessions over the 6-month navigation window, ascending: the
    /// vs-average history and the regularity computation's input.
    @Published var recentSessions: [MyDayStatsSnapshot.SleepSession] = []
    @Published var sleepAssessment: MyDayStatsSnapshot.SleepAssessment?
    /// S4 sleep regularity over the loaded sessions (plan section 4.2,
    /// assumption A7), nil below the computation's night requirement.
    @Published var sleepRegularity: SleepRegularityResult?
    /// The tapped stage-strip segment, for the inspection caption
    /// (AC-D5). Cleared on every load.
    @Published var selectedStripSegment: SleepStageStripView.Segment?
    /// The device whose persisted data this screen renders: the connected
    /// watch, or the last known device while disconnected.
    @Published var dataDeviceId: String?

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    /// Direct repository access for the per-night day load: the graph
    /// series loader only exposes stage events of the latest session, and
    /// day navigation needs the selected night's events. All queries use
    /// existing repository signatures — no domain change.
    private let myDayStatsRepository: any MyDayStatsRepository
    /// Structured subscription to the data-device stream; cancelled with
    /// the view model.
    private var stateTask: Task<Void, Never>?
    private var hasLoaded = false

    /// The day-navigation window: 6 months back (the existing
    /// sleep-history window).
    static let navigationWindowMonths = 6

    public init(
        stateUseCase: DashboardStateUseCaseProtocol,
        graphSeriesUseCase: any GraphSeriesUseCaseProtocol,
        myDayStatsRepository: any MyDayStatsRepository
    ) {
        self.stateUseCase = stateUseCase
        self.graphSeriesUseCase = graphSeriesUseCase
        self.myDayStatsRepository = myDayStatsRepository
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

    // MARK: - Loading

    /// Loads the content of the selected range. The DAY range loads the
    /// selected night through the repository (session, stage events,
    /// vs-average history, regularity); the WEEK/MONTH/YEAR ranges load
    /// the bucketed series through the graph series use case. The heavy
    /// aggregation runs in a `@concurrent` task so it never occupies the
    /// Main actor.
    func load() async {
        hasLoaded = true
        selectedStripSegment = nil
        guard let deviceId = dataDeviceId else {
            series = nil
            nightSession = nil
            nightStageEvents = []
            recentSessions = []
            sleepAssessment = nil
            sleepRegularity = nil
            return
        }
        if selectedRange == .day {
            await loadDay(deviceId: deviceId)
        } else {
            await loadRange(deviceId: deviceId)
        }
    }

    /// Navigates to `date`, clamped to the navigation window (today at
    /// the next edge, the window start at the previous edge), and loads
    /// the day's content. A day without a synced session leaves the
    /// published day state empty so the screen renders its empty states —
    /// never a fabricated value.
    func load(for date: Date) async {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: Date())
        selectedDate = min(max(day, navigationWindowStart), today)
        await load()
    }

    /// Shifts the selected day by `days`, clamped at the window edges.
    func shiftDay(by days: Int) async {
        guard let date = Calendar.current.date(byAdding: .day, value: days, to: selectedDate) else {
            return
        }
        await load(for: date)
    }

    private func loadDay(deviceId: String) async {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let windowStart = navigationWindowStart
        let day = calendar.startOfDay(for: selectedDate)
        let repository = myDayStatsRepository
        let (sessions, assessment) = await Task { @concurrent in
            let sessions = await repository.recentSleepSessions(deviceId: deviceId, since: windowStart)
            let assessment = await repository.latestSleepAssessment(deviceId: deviceId)
            return (sessions.sorted { $0.startDate < $1.startDate }, assessment)
        }.value
        guard !Task.isCancelled else { return }
        recentSessions = sessions
        sleepAssessment = assessment
        sleepRegularity = SleepInsightComputer.regularity(
            sessionStartDates: sessions.map(\.startDate),
            calendar: calendar,
            today: today
        )
        // The night of the selected date: the session in progress at the
        // day's midnight (started the previous evening); the
        // latest-starting session wins. No spanning session means no
        // night — never a fabricated one.
        let night = sessions.filter { session in
            session.startDate < day && (session.endDate == nil || (session.endDate ?? Date()) > day)
        }.max { $0.startDate < $1.startDate }
        nightSession = night
        if let night {
            let events = await Task { @concurrent in
                await repository.sleepStageEvents(deviceId: deviceId, session: night)
            }.value
            nightStageEvents = events.sorted { $0.startDate < $1.startDate }
        } else {
            nightStageEvents = []
        }
    }

    private func loadRange(deviceId: String) async {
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

    // MARK: - Day navigation

    /// The start of the 6-month navigation window.
    var navigationWindowStart: Date {
        let today = Calendar.current.startOfDay(for: Date())
        return Calendar.current.date(byAdding: .month, value: -Self.navigationWindowMonths, to: today) ?? today
    }

    /// Next-day is disabled at today.
    var canGoNext: Bool {
        Calendar.current.startOfDay(for: selectedDate) < Calendar.current.startOfDay(for: Date())
    }

    /// Previous-day is disabled at the window start.
    var canGoPrevious: Bool {
        Calendar.current.startOfDay(for: selectedDate) > navigationWindowStart
    }

    // MARK: - Day view derivations

    /// The hero label: "Last night" for today, "Night of <weekday>" for a
    /// navigated date.
    var heroLabel: String {
        let calendar = Calendar.current
        guard !calendar.isDate(selectedDate, inSameDayAs: Date()) else {
            return String(localized: "Last night")
        }
        return String(
            format: NSLocalizedString("Night of %@", comment: "Sleep detail hero label for a navigated night"),
            DateFormatters.weekdayLabel(selectedDate)
        )
    }

    /// The selected night's asleep duration (deep + light + REM, awake
    /// excluded), compact-formatted, or an em dash without a session.
    var asleepValue: String {
        guard let session = nightSession else { return "—" }
        let asleep = asleepDuration(session)
        guard asleep > 0 else { return "—" }
        return DurationFormatters.detailed(asleep)
    }

    /// The night window caption: start – end times plus the in-bed
    /// duration, e.g. "23:12 – 06:54 · in bed 7h 58m".
    var nightWindowCaption: String? {
        guard let session = nightSession else { return nil }
        let end = session.endDate.map { DateFormatters.timeOfDay($0) } ?? "—"
        return String(
            format: NSLocalizedString(
                "%@ – %@ · in bed %@",
                comment: "Sleep detail hero caption: night window and in-bed duration"
            ),
            DateFormatters.timeOfDay(session.startDate),
            end,
            DurationFormatters.detailed(inBedDuration(session))
        )
    }

    /// The StatRow score cell: the latest assessment's overall score, or
    /// an em dash when there is no assessment.
    var scoreValue: String {
        guard let score = sleepAssessment?.overallScore else { return "—" }
        return "\(score)"
    }

    /// The StatRow vs-average cell: the selected night's asleep duration
    /// minus the recent-sessions average, signed minutes ("+21 min"),
    /// or an em dash without history. The selected night itself is
    /// excluded from the average.
    var vsAverageValue: String? {
        guard let session = nightSession else { return nil }
        let others = recentSessions.filter { $0.startDate != session.startDate }
        guard !others.isEmpty else { return nil }
        let average = others.reduce(0.0) { $0 + asleepDuration($1) } / Double(others.count)
        let deltaMinutes = Int(((asleepDuration(session) - average) / 60).rounded())
        return String(
            format: NSLocalizedString("%+d min", comment: "Sleep detail: vs-average delta in minutes"),
            deltaMinutes
        )
    }

    /// The StatRow bedtime-variation cell (A7): the S4 regularity spread
    /// as "±X min", or an em dash when the computation has too few nights.
    var bedtimeVariationValue: String {
        guard let regularity = sleepRegularity else { return "—" }
        return String(
            format: NSLocalizedString("±%d min", comment: "Sleep detail: bedtime variation cell"),
            Int(regularity.startTimeStdDevMinutes.rounded())
        )
    }

    /// The hero's status badge from the night's score (the session score,
    /// falling back to the assessment score); nil without a score.
    var scoreBadge: StatusBadge? {
        guard
            let score = nightSession?.overallScore ?? sleepAssessment?.overallScore else
        {
            return nil
        }
        switch score {
        case 80...:
            return StatusBadge(text: String(localized: "Good"), tint: .good)
        case 60..<80:
            return StatusBadge(text: String(localized: "Fair"), tint: .info)
        default:
            return StatusBadge(text: String(localized: "Poor"), tint: .warn)
        }
    }

    /// The selected night's stage-strip segments (unknown stage strings
    /// skipped, ascending).
    var stripSegments: [SleepStageStripView.Segment] {
        SleepStageStripView.segments(from: nightStageEvents)
    }

    /// The inspection caption of a tapped strip segment (AC-D5): stage
    /// and its time range.
    func stripCaption(for segment: SleepStageStripView.Segment) -> String {
        "\(segment.stage.localizedName) · \(DateFormatters.timeOfDay(segment.start)) – \(DateFormatters.timeOfDay(segment.end))"
    }

    /// The night's stage distribution rows (Deep/Light/REM/Awake order):
    /// each stage's summed duration from the night's stage events and its
    /// share of the night's known-stage total (unknown stage strings are
    /// skipped, as the strip skips them).
    var stageDistribution: [SleepStageDistribution] {
        let events = nightStageEvents
        let order: [SleepStageStripView.Stage] = [.deep, .light, .rem, .awake]
        let durations = order.map { stage -> TimeInterval in
            events.reduce(0.0) { partial, event in
                guard SleepStageStripView.Stage(rawStage: event.stage) == stage else { return partial }
                return partial + max(0, event.endDate.timeIntervalSince(event.startDate))
            }
        }
        let total = durations.reduce(0, +)
        return order.indices.map { index in
            let duration = durations[index]
            let share = total > 0 ? duration / total : 0
            return SleepStageDistribution(stage: order[index], duration: duration, share: share)
        }
    }

    /// The insight card message (section 6): the deep-early / REM-late
    /// pattern derived from the night's stage distribution — deep sleep
    /// concentrated in the first half of the night and REM in the second
    /// half. Nil when the pattern does not hold.
    var sleepInsight: String? {
        let events = nightStageEvents.sorted { $0.startDate < $1.startDate }
        guard let first = events.first, let last = events.last, last.endDate > first.startDate else {
            return nil
        }
        let midpoint = first.startDate.addingTimeInterval(last.endDate.timeIntervalSince(first.startDate) / 2)
        var deepFirstHalf = 0.0
        var deepSecondHalf = 0.0
        var remFirstHalf = 0.0
        var remSecondHalf = 0.0
        for event in events {
            let duration = max(0, event.endDate.timeIntervalSince(event.startDate))
            let inFirstHalf = event.startDate < midpoint
            switch SleepStageStripView.Stage(rawStage: event.stage) {
            case .deep:
                if inFirstHalf { deepFirstHalf += duration } else { deepSecondHalf += duration }
            case .rem:
                if inFirstHalf { remFirstHalf += duration } else { remSecondHalf += duration }
            default:
                break
            }
        }
        guard
            deepFirstHalf > 0, remSecondHalf > 0,
            deepFirstHalf > deepSecondHalf,
            remSecondHalf > remFirstHalf else
        {
            return nil
        }
        return String(
            localized: "Deep sleep came early in the night and REM came late — the pattern behind your best-rated mornings."
        )
    }

    // MARK: - WEEK / MONTH / YEAR

    /// The week card's takeaway: the weakest night named against the
    /// range's average asleep, when it lands at least 30 minutes below
    /// the average; nil otherwise (section 6).
    func weekTakeaway(sessions: [MyDayStatsSnapshot.SleepSession]) -> String? {
        guard sessions.count >= 2 else { return nil }
        let asleep = sessions.map { asleepDuration($0) }
        let average = asleep.reduce(0, +) / Double(asleep.count)
        guard
            let weakestIndex = asleep.indices.min(by: { asleep[$0] < asleep[$1] }),
            average - asleep[weakestIndex] >= 30 * 60 else
        {
            return nil
        }
        let deficitMinutes = Int(((average - asleep[weakestIndex]) / 60).rounded())
        return String(
            format: NSLocalizedString(
                "Weakest night was %@, %d min below your average.",
                comment: "Sleep detail week card: weakest night vs average"
            ),
            DateFormatters.weekdayLabel(sessions[weakestIndex].startDate),
            deficitMinutes
        )
    }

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
