import Domain
import Foundation
import SwiftUI

/// One stage of the selected night's distribution: its summed duration
/// from the night's stage events and its share of the night's total.
struct SleepStageDistribution: Equatable {
    let stage: SleepStageStripView.Stage
    let duration: TimeInterval
    /// The share of the night's stage total, 0...1.
    let share: Double

    /// The row's duration formatted for the distribution row; an em dash
    /// when the stage never occurred (a zero duration is never rendered
    /// as a formatted value).
    var durationText: String {
        duration > 0 ? DurationFormatters.detailed(duration) : "—"
    }
}

@MainActor
public final class SleepDetailScreenViewModel: ObservableObject {
    /// The selected night, defaulting to last night (the "today"
    /// context for sleep). Navigation clamps it to the 6-month window.
    @Published var selectedDate = Date()
    /// The week aggregation of sleep sessions (the permanent "This week"
    /// card), loaded together with the selected night.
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
    /// Sleep history queries for the per-night day load: the graph series
    /// loader only exposes stage events of the latest session, and day
    /// navigation needs the selected night's events.
    private let sleepDetailUseCase: any SleepDetailUseCaseProtocol
    private let graphSeriesUseCase: any GraphSeriesUseCaseProtocol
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
        sleepDetailUseCase: any SleepDetailUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.graphSeriesUseCase = graphSeriesUseCase
        self.sleepDetailUseCase = sleepDetailUseCase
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

    /// Loads the content of the screen together: the selected night
    /// (session, stage events, vs-average history, regularity) through
    /// the sleep detail use case, plus the week aggregation through the
    /// graph series use case for the permanent "This week" card. The
    /// heavy aggregation runs in a `@concurrent` task so it never
    /// occupies the Main actor.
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
        await loadDay(deviceId: deviceId)
        await loadWeekSeries(deviceId: deviceId)
    }

    /// Navigates to `date`, clamped to the navigation window (today at
    /// the next edge, the window start at the previous edge), and loads
    /// the day's content. A day without a synced session leaves the
    /// published day state empty so the screen renders its empty states —
    /// never a fabricated value.
    func load(for date: Date) async {
        selectedDate = navigationWindow.clamp(date)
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
        let useCase = sleepDetailUseCase
        let (sessions, assessment) = await Task { @concurrent in
            let sessions = await useCase.recentSleepSessions(deviceId: deviceId, since: windowStart)
            let assessment = await useCase.latestSleepAssessment(deviceId: deviceId)
            return (sessions.sorted { $0.startDate < $1.startDate }, assessment)
        }.value
        guard !Task.isCancelled else { return }
        recentSessions = sessions
        sleepAssessment = assessment
        sleepRegularity = useCase.sleepRegularity(
            sessionStartDates: sessions.map(\.startDate),
            calendar: calendar,
            today: today
        )
        // The night of the selected date: the session in progress at the
        // day's midnight (started the previous evening); the
        // latest-starting session wins. No spanning session means no
        // night — never a fabricated one. The selection rule lives in
        // the sleep detail use case.
        let night = useCase.selectNight(at: day, in: sessions)
        nightSession = night
        if let night {
            let events = await Task { @concurrent in
                await useCase.sleepStageEvents(deviceId: deviceId, session: night)
            }.value
            nightStageEvents = events.sorted { $0.startDate < $1.startDate }
        } else {
            nightStageEvents = []
        }
    }

    /// The permanent "This week" card's aggregation: the week's sleep
    /// sessions from the loaded graph series.
    private func loadWeekSeries(deviceId: String) async {
        let graphSeries = graphSeriesUseCase
        series = await Task { @concurrent in
            await graphSeries.execute(
                deviceId: deviceId,
                metric: .sleep,
                range: .week,
                now: Date()
            )
        }.value
    }

    // MARK: - Day navigation

    /// The shared day-navigation window of the screen.
    private var navigationWindow: DayNavigationWindow {
        DayNavigationWindow(monthsBack: Self.navigationWindowMonths)
    }

    /// The start of the navigation window.
    var navigationWindowStart: Date {
        navigationWindow.start
    }

    /// Next-day is disabled at today.
    var canGoNext: Bool {
        navigationWindow.canGoNext(from: selectedDate)
    }

    /// Previous-day is disabled at the window start.
    var canGoPrevious: Bool {
        navigationWindow.canGoPrevious(from: selectedDate)
    }

    // MARK: - Day view derivations

    /// The hero label: "Last night" for today, the selected date's
    /// full `dayTitle` (e.g. "Tuesday, June 10") when navigated — the
    /// HTML `renderSleep` behavior.
    var heroLabel: String {
        let calendar = Calendar.current
        guard !calendar.isDate(selectedDate, inSameDayAs: Date()) else {
            return String(localized: "Last night")
        }
        return DateFormatters.dayTitle(selectedDate)
    }

    /// The selected night's asleep duration (deep + light + REM, awake
    /// excluded), compact-formatted, or an em dash without a session.
    var asleepValue: String {
        guard let session = nightSession else { return "—" }
        let asleep = session.asleepDuration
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
            DurationFormatters.detailed(session.inBedDuration)
        )
    }

    /// The hero's asleep duration as parts with small unit spans (the
    /// HTML `7<span class="unit">h</span> 42<span class="unit">m</span>`
    /// grammar), rendered before the full-size "asleep" suffix; nil
    /// without a usable session.
    var asleepValueParts: [MetricCardValuePart]? {
        guard let session = nightSession else { return nil }
        let asleep = session.asleepDuration
        guard asleep > 0 else { return nil }
        return MetricCardValuePart.durationParts(asleep)
    }

    /// The StatRow score cell: the selected night's own score — the
    /// session's persisted score, falling back to the assessment score
    /// exactly like the badge above it — or an em dash without one.
    var scoreValue: String {
        guard let score = SleepScoreContent.score(session: nightSession, assessment: sleepAssessment) else {
            return "—"
        }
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
        let average = others.reduce(0.0) { $0 + $1.asleepDuration } / Double(others.count)
        let deltaMinutes = Int(((session.asleepDuration - average) / 60).rounded())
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
    /// falling back to the assessment score): the score plus its band
    /// word, e.g. "84 good" (the HTML `#sleep-score-pill` text), tinted
    /// by the band. Nil without a score.
    var scoreBadge: StatusBadge? {
        guard let score = SleepScoreContent.score(session: nightSession, assessment: sleepAssessment) else {
            return nil
        }
        return SleepScoreContent.badge(score: score)
    }

    /// The selected night's stage-strip segments (unknown stage strings
    /// skipped, ascending).
    var stripSegments: [SleepStageStripView.Segment] {
        SleepStageStripView.segments(from: nightStageEvents)
    }

    /// The inspection caption of a tapped strip segment (AC-D5): the
    /// HTML `stageTimeline` format — stage, time range and duration.
    func stripCaption(for segment: SleepStageStripView.Segment) -> String {
        let minutes = Int(((segment.end.timeIntervalSince(segment.start)) / 60).rounded())
        return "\(segment.stage.localizedName) · \(DateFormatters.timeOfDay(segment.start)) – "
            + "\(DateFormatters.timeOfDay(segment.end)) · \(minutes) \(String(localized: "min"))"
    }

    /// The always-present strip caption row's text: the tapped segment's
    /// inspection caption, or the localized drag hint while no segment is
    /// selected.
    var stripCaptionText: String {
        let hint = String(localized: "Drag for other nights · tap a segment to inspect it")
        return selectedStripSegment.map { stripCaption(for: $0) } ?? hint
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
        guard SleepNightInsightComputer.hasDeepEarlyRemLatePattern(events: nightStageEvents) else { return nil }
        return String(
            // swiftlint:disable:next line_length long localized string
            localized: "Deep sleep came early in the night and REM came late — the pattern behind your best-rated mornings."
        )
    }

    // MARK: - This week

    /// The permanent "This week" card's sessions: the week aggregation
    /// of the loaded graph series.
    var weekSessions: [MyDayStatsSnapshot.SleepSession] {
        series?.sleepSessions ?? []
    }

    /// The week card's average-asleep derivation: nil when the week has
    /// no sessions, so the card renders its em-dash empty value then.
    var weekAverageAsleep: TimeInterval? {
        weekSessions.isEmpty ? nil : averageAsleep(sessions: weekSessions)
    }

    /// The week card's average asleep as h/m value parts (the HTML
    /// `7h 21m` grammar); nil when the week has no sessions.
    var weekAverageValueParts: [MetricCardValuePart]? {
        weekAverageAsleep.map { MetricCardValuePart.durationParts($0) }
    }

    /// The week card's takeaway derivation over the loaded week
    /// sessions (the weakest-night sentence, nil when it does not hold).
    var weekCardTakeaway: String? {
        weekTakeaway(sessions: weekSessions)
    }

    /// The week card's takeaway: the weakest night named against the
    /// week's average asleep, when it lands at least 30 minutes below
    /// the average; nil otherwise (section 6).
    func weekTakeaway(sessions: [MyDayStatsSnapshot.SleepSession]) -> String? {
        guard sessions.count >= 2 else { return nil }
        let asleep = sessions.map(\.asleepDuration)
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

    // MARK: - Averages

    func averageAsleep(sessions: [MyDayStatsSnapshot.SleepSession]) -> TimeInterval {
        let count = Double(max(sessions.count, 1))
        return sessions.reduce(0.0) { $0 + $1.asleepDuration } / count
    }
}
