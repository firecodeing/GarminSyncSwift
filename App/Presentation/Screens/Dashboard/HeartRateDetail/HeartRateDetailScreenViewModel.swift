import Domain
import Foundation
import SwiftUI

@MainActor
public final class HeartRateDetailScreenViewModel: ObservableObject {
    /// The selected day, defaulting to today. Navigation clamps it to the
    /// 30-day window.
    @Published var selectedDate = Date()
    /// The selected day's heart-rate series (minute-by-minute), anchored
    /// at the end of the selected day so the day range covers exactly
    /// that calendar day.
    @Published var series: GraphSeriesSnapshot?
    /// The derived 30-day resting heart rate series shown by the trend
    /// chart, anchored at `trendWindowEnd` (paging re-anchors it).
    @Published var restingSnapshot: RestingHeartRateSnapshot?
    /// The resting series the hero's selected-day lookups read: anchored
    /// at the selected day, independent of the trend chart's paged
    /// window, so paging the chart back never blanks the hero of the
    /// day being viewed.
    @Published var heroRestingSnapshot: RestingHeartRateSnapshot?
    /// The end date of the loaded 30-day resting trend window; paging
    /// steps it back/forward through history.
    @Published var trendWindowEnd = Date()
    /// The most recent heart-rate sample, for the live-style chip —
    /// gated to today (assumption A3).
    @Published var sampleDate: Date?
    @Published var latestHeartRate: Int?
    /// The latest LIVE heart rate from the watch's real-time stream,
    /// published while a live session is active; nil when the watch
    /// has not reported one. The chip prefers this over the persisted
    /// sample while today is selected.
    @Published var liveHeartRate: Int?
    /// The device whose persisted data this screen renders: the connected
    /// watch, or the last known device while disconnected.
    @Published var dataDeviceId: String?
    /// The band boundaries driving the day curve's zone colors and y
    /// domain: the user's real watch zones when synced, else the HTML
    /// design constants.
    @Published private(set) var zoneBoundaries: HeartRateZone.Boundaries = .design

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let healthStatsUseCase: DashboardHealthStatsUseCaseProtocol
    private let graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    private let restingHeartRateUseCase: any RestingHeartRateUseCaseProtocol
    private let liveMetricsUseCase: (any LiveMetricsUseCaseProtocol)?
    private let hrZonesUseCase: (any HrZonesUseCaseProtocol)?
    /// Structured subscription to the data-device stream; cancelled with
    /// the view model.
    private var stateTask: Task<Void, Never>?
    /// Structured subscription to the live snapshot stream; cancelled
    /// with the view model.
    private var liveTask: Task<Void, Never>?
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
        healthStatsUseCase: DashboardHealthStatsUseCaseProtocol,
        graphSeriesUseCase: any GraphSeriesUseCaseProtocol,
        restingHeartRateUseCase: any RestingHeartRateUseCaseProtocol,
        liveMetricsUseCase: (any LiveMetricsUseCaseProtocol)? = nil,
        hrZonesUseCase: (any HrZonesUseCaseProtocol)? = nil
    ) {
        self.stateUseCase = stateUseCase
        self.healthStatsUseCase = healthStatsUseCase
        self.graphSeriesUseCase = graphSeriesUseCase
        self.restingHeartRateUseCase = restingHeartRateUseCase
        self.liveMetricsUseCase = liveMetricsUseCase
        self.hrZonesUseCase = hrZonesUseCase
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
        if let liveMetricsUseCase {
            let liveState = liveMetricsUseCase.execute()
            liveTask = Task { [weak self] in
                for await snapshot in liveState.snapshot {
                    self?.liveHeartRate = snapshot?.heartRate
                }
            }
        }
    }

    // MARK: - Live session

    /// Starts the watch's live metrics session so the top-right chip
    /// reports the heart rate in real time while the screen is visible.
    /// No-op without a live metrics use case.
    func startLive() {
        guard let liveMetricsUseCase else { return }
        Task { @concurrent in
            await liveMetricsUseCase.start()
        }
    }

    /// Stops the live session when the screen leaves the hierarchy —
    /// the same lifecycle the Live Metrics screen follows. No-op
    /// without a live metrics use case.
    func stopLive() {
        guard let liveMetricsUseCase else { return }
        Task { @concurrent in
            await liveMetricsUseCase.stop()
        }
    }

    // MARK: - Loading

    /// Loads the content of the screen together: the latest sample
    /// (today-gated chip), the selected day's series anchored at the end
    /// of the selected day, and the 30-day resting series. The heavy
    /// aggregation runs in a `@concurrent` task so it never occupies the
    /// Main actor.
    func load() async {
        hasLoaded = true
        trendHitHistoryEdge = false
        guard let deviceId = dataDeviceId else {
            sampleDate = nil
            latestHeartRate = nil
            series = nil
            restingSnapshot = nil
            heroRestingSnapshot = nil
            return
        }
        await loadDay(deviceId: deviceId)
    }

    private func loadDay(deviceId: String) async {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: selectedDate)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: day) ?? Date()
        let healthStats = healthStatsUseCase
        let graphSeries = graphSeriesUseCase
        let resting = restingHeartRateUseCase
        let hrZones = hrZonesUseCase
        let windowEnd = trendWindowEnd
        let (snapshot, loaded, restingLoaded, heroResting, zones) = await Task { @concurrent in
            let snapshot = await healthStats.execute(deviceId: deviceId, now: Date())
            let loaded = await graphSeries.execute(
                deviceId: deviceId,
                metric: .heartRate,
                range: .day,
                now: dayEnd
            )
            let restingLoaded = await resting.execute(deviceId: deviceId, now: windowEnd)
            // The hero reads the selected day's resting value: its series is
            // anchored at that day, not at the trend chart's paged window.
            let heroResting = await resting.execute(deviceId: deviceId, now: dayEnd)
            let zones = await hrZones?.execute(deviceId: deviceId)
            return (snapshot, loaded, restingLoaded, heroResting, zones)
        }.value
        guard !Task.isCancelled else { return }
        let today = calendar.startOfDay(for: Date())
        if let point = snapshot.lastHeartRate, point.timestamp >= today {
            sampleDate = point.timestamp
            latestHeartRate = point.heartRate
        } else {
            sampleDate = nil
            latestHeartRate = nil
        }
        series = loaded
        restingSnapshot = restingLoaded
        heroRestingSnapshot = heroResting
        if let boundaries = HeartRateZone.Boundaries.fromZones(zones) {
            zoneBoundaries = boundaries
        }
    }

    /// Navigates to `date`, clamped to the 30-day navigation window
    /// (today at the next edge, the window start at the previous edge),
    /// and loads the day's content. A day without synced samples leaves
    /// the published series empty so the screen renders its empty states
    /// — never a fabricated value.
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

    // MARK: - Trend window paging (AC-D13)

    /// Pages the 30-day resting trend window back/forward through
    /// history. Forward paging clamps at today (the component returns
    /// nil at the edge — the swipe does nothing). Backward paging steps
    /// the window through the resting use case's `now` anchor; the first
    /// empty paged window marks the history edge — it renders its empty
    /// state and further backward paging does nothing. A tap or
    /// sub-threshold drag never reaches this method (the selection
    /// overlay separates the two by the 40 pt threshold).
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
        let resting = restingHeartRateUseCase
        let snapshot = await Task { @concurrent in
            await resting.execute(deviceId: deviceId, now: newEnd)
        }.value
        guard !Task.isCancelled else { return }
        restingSnapshot = snapshot
        if direction == .previous {
            trendHitHistoryEdge = snapshot.days.isEmpty
        }
    }

    // MARK: - Day navigation

    /// The start of the 30-day navigation window.
    var navigationWindowStart: Date {
        let today = Calendar.current.startOfDay(for: Date())
        return Calendar.current.date(byAdding: .day, value: -Self.navigationWindowDays, to: today) ?? today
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

    /// The live chip's text, "N now": the watch's real-time heart rate
    /// while a live session reports one and today is selected, otherwise
    /// the latest persisted sample (today-gated, A3); nil when neither
    /// exists — the chip is omitted then.
    var liveChipText: String? {
        let chipValue = viewingTodayHeartRate
        return chipValue.map {
            String(format: NSLocalizedString("%d now", comment: "Heart rate live chip"), $0)
        }
    }

    /// The heart rate the chip reports: the live value while today is
    /// selected and the watch reports one, else the persisted sample.
    private var viewingTodayHeartRate: Int? {
        let isViewingToday = Calendar.current.isDate(selectedDate, inSameDayAs: Date())
        if isViewingToday, let liveHeartRate {
            return liveHeartRate
        }
        return latestHeartRate
    }

    /// The selected day's series as chart points.
    var dayPoints: [ChartPoint] {
        (series?.points ?? []).map { ChartPoint(date: $0.date, value: $0.value) }
    }

    /// The StatRow min cell of the selected day, or an em dash. The raw
    /// sample statistics take precedence over the plotted series, whose
    /// points degrade to hourly averages on heavy days.
    var dayMinValue: String {
        if let min = series?.rawStats?.min {
            return NumberFormatters.decimal0(min)
        }
        return dayPoints.map(\.value).min().map { NumberFormatters.decimal0($0) } ?? "—"
    }

    /// The StatRow average cell of the selected day, or an em dash.
    var dayAverageValue: String {
        if let average = series?.rawStats?.average {
            return NumberFormatters.decimal0(average)
        }
        let values = dayPoints.map(\.value)
        guard !values.isEmpty else { return "—" }
        return NumberFormatters.decimal0(values.reduce(0, +) / Double(values.count))
    }

    /// The StatRow max cell of the selected day, or an em dash.
    var dayMaxValue: String {
        if let max = series?.rawStats?.max {
            return NumberFormatters.decimal0(max)
        }
        return dayPoints.map(\.value).max().map { NumberFormatters.decimal0($0) } ?? "—"
    }

    /// The minute-by-minute card's takeaway naming the day's peak with
    /// its time and zone, or nil without samples (section 6). The raw
    /// sample statistics take precedence over the plotted series, whose
    /// points degrade to hourly averages on heavy days.
    var peakTakeaway: String? {
        if let rawStats = series?.rawStats {
            return Self.peakTakeawayText(
                value: rawStats.max,
                date: rawStats.maxDate,
                boundaries: zoneBoundaries
            )
        }
        guard let peak = dayPoints.max(by: { $0.value < $1.value }) else { return nil }
        return Self.peakTakeawayText(value: peak.value, date: peak.date, boundaries: zoneBoundaries)
    }

    private static func peakTakeawayText(
        value: Double,
        date: Date?,
        boundaries: HeartRateZone.Boundaries
    ) -> String {
        String(
            format: NSLocalizedString(
                "Peak of %d bpm around %@ (%@).",
                comment: "Heart rate detail: day peak takeaway with zone"
            ),
            Int(value.rounded()),
            date.map { DateFormatters.timeOfDay($0) } ?? "—",
            HeartRateZone.name(forBpm: value, boundaries: boundaries)
        )
    }

    /// The resting value of the selected date from the 30-day resting
    /// series, or nil when the day has no derived resting point.
    var restingValueForSelectedDate: Int? {
        restingValue(on: selectedDate)
    }

    private func restingValue(on date: Date) -> Int? {
        let calendar = Calendar.current
        guard
            let point = heroRestingSnapshot?.days.first(where: {
                calendar.isDate($0.date, inSameDayAs: date)
            }) else
        {
            return nil
        }
        return Int(point.value.rounded())
    }

    /// The resting card's delta badge vs the previous day ("Down 3"/"Up
    /// 2"/"—"); nil when either day has no resting point.
    var restingDeltaBadge: StatusBadge? {
        let calendar = Calendar.current
        let previousDate = calendar.date(byAdding: .day, value: -1, to: selectedDate) ?? selectedDate
        guard
            let current = restingValueForSelectedDate,
            let previous = restingValue(on: previousDate) else
        {
            return nil
        }
        let delta = current - previous
        if delta < 0 {
            return StatusBadge(
                text: String(format: NSLocalizedString("Down %d", comment: "Resting delta badge: down"), -delta),
                tint: .good
            )
        }
        if delta > 0 {
            return StatusBadge(
                text: String(format: NSLocalizedString("Up %d", comment: "Resting delta badge: up"), delta),
                tint: .warn
            )
        }
        return StatusBadge(text: "—", tint: .info)
    }

    /// The resting card's takeaway vs the 30-day average, or nil when
    /// either value is missing (section 6).
    var restingTakeaway: String? {
        guard
            let value = restingValueForSelectedDate,
            let average = heroRestingSnapshot?.thirtyDayAverage else
        {
            return nil
        }
        let delta = value - average
        if delta <= -2 {
            return String(
                format: NSLocalizedString(
                    "Lower than your 30-day average of %d.",
                    comment: "Resting takeaway: below average"
                ),
                average
            )
        }
        if delta >= 2 {
            return String(
                format: NSLocalizedString(
                    "Higher than your 30-day average of %d.",
                    comment: "Resting takeaway: above average"
                ),
                average
            )
        }
        return String(
            format: NSLocalizedString("In line with your 30-day average of %d.", comment: "Resting takeaway: in line"),
            average
        )
    }

    // MARK: - Resting trend derivations

    /// The 30-day resting series of the current trend window.
    var restingTrendPoints: [ChartPoint] {
        restingSnapshot?.days ?? []
    }

    /// The trend card's value line: "Last 30 days" for the most recent
    /// window, a range label for earlier paged windows (AC-D13).
    var restingTrendWindowLabel: String {
        TrendLineChart.windowLabel(windowEnd: trendWindowEnd, today: Date())
    }

    /// The trend card's takeaway: the direction of the resting trend over
    /// the loaded window, only when one exists (section 6).
    var trendTakeaway: String? {
        let points = restingTrendPoints
        guard points.count >= 2 else { return nil }
        let slope = points[points.count - 1].value - points[0].value
        if slope <= -2 {
            return String(localized: "Trending down over this 30-day window.")
        }
        if slope >= 2 {
            return String(localized: "Trending up over this 30-day window.")
        }
        return nil
    }

    /// The insight card message: the resting trend direction with its
    /// readiness link, hidden when the series is too short (< 7 days) or
    /// the slope is negligible (section 6).
    var insightMessage: String? {
        let points = restingTrendPoints
        guard points.count >= 7 else { return nil }
        let slope = points[points.count - 1].value - points[0].value
        guard abs(slope) >= 2 else { return nil }
        if slope < 0 {
            return String(
                localized: "Your resting heart rate is trending down over this 30-day window — a sign your recovery is improving, which supports your readiness score."
            )
        }
        return String(
            localized: "Your resting heart rate is trending up over this 30-day window — recovery may be lagging."
        )
    }

    // MARK: - Minute card title

    /// The minute-by-minute card's title (the HTML head shows the title
    /// only): "Today, minute by minute", or the selected day's title
    /// when navigated.
    var minuteCardTitle: String {
        let calendar = Calendar.current
        guard !calendar.isDate(selectedDate, inSameDayAs: Date()) else {
            return String(localized: "Today, minute by minute")
        }
        return String(
            format: NSLocalizedString(
                "%@, minute by minute",
                comment: "Heart rate detail minute card title for a navigated day"
            ),
            DateFormatters.dayTitle(selectedDate)
        )
    }
}
