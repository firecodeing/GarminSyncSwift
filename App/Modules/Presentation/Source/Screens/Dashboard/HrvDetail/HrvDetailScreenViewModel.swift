import Domain
import Foundation
import SwiftUI

@MainActor
public final class HrvDetailScreenViewModel: ObservableObject {
    @Published var selectedRange: GraphRange = .day
    /// The selected night, defaulting to last night (the "today"
    /// context for HRV). Navigation clamps it to the 30-day window.
    @Published var selectedDate = Date()
    /// The selected day's HRV series (the hero chart's day range,
    /// anchored at the end of the selected day).
    @Published var series: GraphSeriesSnapshot?
    /// The persisted HRV summary (baseline, weekly average).
    @Published var hrvSummary: MyDayStatsSnapshot.HrvSummary?
    /// The selected night's persisted HRV summary (the watch-reported night
    /// average), or nil when the watch reported no summary for that night —
    /// the hero then renders its em-dash state.
    @Published var selectedNightSummary: MyDayStatsSnapshot.HrvSummary?
    /// The 30-day trend series, ending at `trendWindowEnd` (paging
    /// re-anchors it).
    @Published var trendSeries: GraphSeriesSnapshot?
    /// The end date of the loaded 30-day trend window.
    @Published var trendWindowEnd = Date()
    /// The device whose persisted data this screen renders: the connected
    /// watch, or the last known device while disconnected.
    @Published var dataDeviceId: String?

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let myDayStatsUseCase: MyDayStatsUseCaseProtocol
    private let graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    private let hrvNightSummaryUseCase: HrvNightSummaryUseCaseProtocol
    /// Structured subscription to the data-device stream; cancelled with
    /// the view model.
    private var stateTask: Task<Void, Never>?
    private var hasLoaded = false
    /// Set when a backward-paged window loads empty: the history edge —
    /// further backward paging does nothing (AC-D13).
    private var trendHitHistoryEdge = false

    /// The day-navigation window: the 30 calendar days the sample fetch
    /// covers (today−29…today) — one day further back would always be
    /// empty.
    static let navigationWindowDays = 29

    public init(
        stateUseCase: DashboardStateUseCaseProtocol,
        myDayStatsUseCase: MyDayStatsUseCaseProtocol,
        graphSeriesUseCase: any GraphSeriesUseCaseProtocol,
        hrvNightSummaryUseCase: HrvNightSummaryUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.myDayStatsUseCase = myDayStatsUseCase
        self.graphSeriesUseCase = graphSeriesUseCase
        self.hrvNightSummaryUseCase = hrvNightSummaryUseCase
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

    /// Loads the persisted HRV summary, the selected day's series (the
    /// hero chart, anchored at the end of the selected day) and the
    /// 30-day trend series ending at the current trend window. The heavy
    /// aggregation runs in a `@concurrent` task so it never occupies the
    /// Main actor.
    func load() async {
        hasLoaded = true
        trendHitHistoryEdge = false
        guard let deviceId = dataDeviceId else {
            hrvSummary = nil
            selectedNightSummary = nil
            series = nil
            trendSeries = nil
            return
        }
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: selectedDate)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: day) ?? Date()
        let myDayStats = myDayStatsUseCase
        let graphSeries = graphSeriesUseCase
        let hrvNightSummary = hrvNightSummaryUseCase
        let windowEnd = trendWindowEnd
        let (snapshot, dayLoaded, trendLoaded, nightSummary) = await Task { @concurrent in
            let snapshot = await myDayStats.execute(deviceId: deviceId, now: Date())
            let dayLoaded = await graphSeries.execute(
                deviceId: deviceId,
                metric: .hrv,
                range: .day,
                now: dayEnd
            )
            let trendLoaded = await graphSeries.execute(
                deviceId: deviceId,
                metric: .hrv,
                range: .month,
                now: windowEnd
            )
            let nightSummary = await hrvNightSummary.forDay(deviceId: deviceId, day: day)
            return (snapshot, dayLoaded, trendLoaded, nightSummary)
        }.value
        guard !Task.isCancelled else { return }
        hrvSummary = snapshot.hrv.summary
        selectedNightSummary = nightSummary
        series = dayLoaded
        trendSeries = trendLoaded
    }

    /// Navigates to `date`, clamped to the 30-day navigation window
    /// (today at the next edge, the window start at the previous edge),
    /// and loads the day's content. A day without synced samples leaves
    /// the published series empty so the screen renders its em-dash
    /// states — never a fabricated value.
    func load(for date: Date) async {
        selectedDate = navigationWindow.clamp(date)
        await load()
    }

    /// Shifts the selected day by `days`, clamped at the window edges,
    /// and loads the day's content.
    func shiftDay(by days: Int) async {
        guard let date = Calendar.current.date(byAdding: .day, value: days, to: selectedDate) else {
            return
        }
        await load(for: date)
    }

    // MARK: - Trend window paging (AC-D13)

    /// Pages the 30-day trend window back/forward through history,
    /// re-anchoring the series loader at the paged end date so the
    /// baseline band, axes and average rule recompute per window.
    /// Forward paging clamps at today; the first empty backward-paged
    /// window marks the history edge (the swipe then does nothing).
    func pageTrend(direction: ChartNavigationDirection) async {
        guard let deviceId = dataDeviceId else { return }
        switch direction {
        case .next:
            guard !Calendar.current.isDate(trendWindowEnd, inSameDayAs: Date()) else { return }
            trendHitHistoryEdge = false
        case .previous:
            guard !trendHitHistoryEdge else { return }
        }
        guard
            let newEnd = TrendLineChart.pageEndDate(
                from: trendWindowEnd,
                direction: direction,
                today: Date(),
                oldestSample: nil
            ) else
        {
            return
        }
        trendWindowEnd = newEnd
        let graphSeries = graphSeriesUseCase
        let snapshot = await Task { @concurrent in
            await graphSeries.execute(
                deviceId: deviceId,
                metric: .hrv,
                range: .month,
                now: newEnd
            )
        }.value
        guard !Task.isCancelled else { return }
        trendSeries = snapshot
        if direction == .previous {
            trendHitHistoryEdge = snapshot.points.isEmpty
        }
    }

    // MARK: - Day navigation

    /// The shared day-navigation window of the screen.
    private var navigationWindow: DayNavigationWindow {
        DayNavigationWindow(daysBack: Self.navigationWindowDays)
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

    /// The selected day's series as chart points (the hero chart).
    var dayPoints: [ChartPoint] {
        (series?.points ?? []).map { ChartPoint(date: $0.date, value: $0.value) }
    }

    /// The selected night's watch-reported average ms from the persisted
    /// summary entry dated within the selected day, or nil when the watch
    /// reported no summary for that night — never computed from raw samples.
    var selectedNightAverage: Double? {
        selectedNightSummary?.lastNightAverage
    }

    /// The hero value, or an em dash.
    var heroValue: String {
        guard let average = selectedNightAverage else { return "—" }
        return NumberFormatters.decimal0(average)
    }

    /// The hero label: "Last night" for today, "Night of <weekday>" for a
    /// navigated night.
    var heroLabel: String {
        let calendar = Calendar.current
        guard !calendar.isDate(selectedDate, inSameDayAs: Date()) else {
            return String(localized: "Last night")
        }
        return String(
            format: NSLocalizedString("Night of %@", comment: "HRV detail hero label for a navigated night"),
            DateFormatters.weekdayLabel(selectedDate)
        )
    }

    /// The hero's status badge from `HrvStatusMapper`, tinted by the
    /// balance gauge's zone mapping (balanced good, low/high warn, no
    /// baseline info); nil without a last-night value.
    var hrvBadge: StatusBadge? {
        guard let average = selectedNightAverage, let summary = hrvSummary else { return nil }
        let text = HrvStatusMapper.shortStatus(lastNight: average, summary: summary)
        guard
            let lower = summary.baselineBalancedLower,
            let upper = summary.baselineBalancedUpper,
            upper > lower else
        {
            return StatusBadge(text: text, tint: .info)
        }
        let zone = HrvBalanceZone.containing(average, baseline: (lower, upper))
        return StatusBadge(text: text, tint: zone == .balanced ? .good : .warn)
    }

    /// The hero chart's reference band: the persisted baseline balanced
    /// range, or nil when there is no baseline (a band is never
    /// fabricated).
    var baselineBand: (range: ClosedRange<Double>, fillOpacity: Double)? {
        guard
            let lower = hrvSummary?.baselineBalancedLower,
            let upper = hrvSummary?.baselineBalancedUpper,
            upper > lower else
        {
            return nil
        }
        return (range: lower...upper, fillOpacity: 0.12)
    }

    /// The hero's takeaway against the persisted baseline, or nil when
    /// the baseline or the selected night's average is missing.
    var heroTakeaway: String? {
        guard
            let average = selectedNightAverage,
            let lower = hrvSummary?.baselineBalancedLower,
            let upper = hrvSummary?.baselineBalancedUpper,
            upper > lower else
        {
            return nil
        }
        switch HrvBalanceZone.containing(average, baseline: (lower, upper)) {
        case .below:
            return String(
                localized: "Last night's average sits below your baseline — recovery may be lagging."
            )
        case .balanced:
            return String(
                localized: "Last night's average sits inside your baseline zone — recovery is on track."
            )
        case .above:
            return String(localized: "Last night's average sits above your baseline.")
        }
    }

    // MARK: - StatRow derivations

    var weeklyAverageValue: String {
        guard let weekly = hrvSummary?.weeklyAverage else { return "—" }
        return NumberFormatters.decimal0(weekly)
    }

    var baselineLowValue: String {
        guard let lower = hrvSummary?.baselineBalancedLower else { return "—" }
        return NumberFormatters.decimal0(lower)
    }

    var baselineHighValue: String {
        guard let upper = hrvSummary?.baselineBalancedUpper else { return "—" }
        return NumberFormatters.decimal0(upper)
    }

    // MARK: - 30-day trend derivations

    /// The 30-day trend series as chart points.
    var trendPoints: [ChartPoint] {
        (trendSeries?.points ?? []).map { ChartPoint(date: $0.date, value: $0.value) }
    }

    /// The trend chart's reference band, recomputed per paged window from
    /// the loaded series' summary (falling back to the snapshot slice).
    var trendBaselineBand: (range: ClosedRange<Double>, fillOpacity: Double)? {
        let summary = trendSeries?.hrvSummary ?? hrvSummary
        guard
            let lower = summary?.baselineBalancedLower,
            let upper = summary?.baselineBalancedUpper,
            upper > lower else
        {
            return nil
        }
        return (range: lower...upper, fillOpacity: 0.12)
    }

    /// The trend card's value line: "Last 30 days" for the most recent
    /// window, a range label for earlier paged windows (AC-D13).
    var trendWindowLabel: String {
        TrendLineChart.windowLabel(windowEnd: trendWindowEnd, today: Date())
    }

    /// The insight card message: the position of the selected night
    /// within the persisted baseline band, or nil when the baseline or
    /// the average is missing (section 6).
    var insightMessage: String? {
        guard
            let average = selectedNightAverage,
            let lower = hrvSummary?.baselineBalancedLower,
            let upper = hrvSummary?.baselineBalancedUpper,
            upper > lower else
        {
            return nil
        }
        switch HrvBalanceZone.containing(average, baseline: (lower, upper)) {
        case .below:
            return String(
                localized: "Your HRV is below your baseline band — recovery may be lagging."
            )
        case .balanced:
            return String(
                localized: "Your HRV sits inside your baseline band — recovery is on track."
            )
        case .above:
            return String(localized: "Your HRV is above your baseline band.")
        }
    }
}
