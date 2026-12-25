import Domain
import Foundation
import SwiftUI

/// Everything derived for one day from its stress samples.
struct DayStats {
    let averageScore: Int?
    let restDuration: TimeInterval
    let lowDuration: TimeInterval
    let mediumDuration: TimeInterval
    let highDuration: TimeInterval
    let unmeasurableDuration: TimeInterval
}

@MainActor
public final class StressDetailScreenViewModel: ObservableObject {
    /// The selected day, defaulting to today. Navigation clamps it to the
    /// 30-day window.
    @Published var selectedDate = Date()
    @Published var selectedRange: GraphRange = .day
    @Published var series: GraphSeriesSnapshot?
    @Published var stressSamples: [MyDayStatsSnapshot.StressPoint] = []
    /// Activity markers over the 30-day navigation window, for the day
    /// chart's timeline dots (AC-D7).
    @Published var stressMarkers: [MyDayStatsSnapshot.ActivityMarker] = []
    /// The device whose persisted data this screen renders: the connected
    /// watch, or the last known device while disconnected.
    @Published var dataDeviceId: String?

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let myDayStatsUseCase: MyDayStatsUseCaseProtocol
    private let graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    /// Structured subscription to the data-device stream; cancelled with
    /// the view model.
    private var stateTask: Task<Void, Never>?
    private var hasLoaded = false

    /// The day-navigation window: the 30 calendar days the sample fetch
    /// covers (today−29…today) — one day further back would always be
    /// empty.
    static let navigationWindowDays = 29

    public init(
        stateUseCase: DashboardStateUseCaseProtocol,
        myDayStatsUseCase: MyDayStatsUseCaseProtocol,
        graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.myDayStatsUseCase = myDayStatsUseCase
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

    /// Loads the stress samples and markers of the navigation window and
    /// the bucketed series for the selected range, anchored on the end of
    /// the selected day so the Day range covers exactly the selected
    /// calendar day. The heavy aggregation runs in a `@concurrent` task
    /// so it never occupies the Main actor.
    func load() async {
        hasLoaded = true
        guard let deviceId = dataDeviceId else {
            stressSamples = []
            stressMarkers = []
            series = nil
            return
        }
        let range = selectedRange
        let myDayStats = myDayStatsUseCase
        let graphSeries = graphSeriesUseCase
        let day = Calendar.current.startOfDay(for: selectedDate)
        // The day range is anchored at the navigated day; the week, month
        // and year ranges describe the current week/month/year around
        // today, matching their chart domains and "This week" labels.
        let now = range == .day
            ? (Calendar.current.date(byAdding: .day, value: 1, to: day) ?? Date())
            : Date()
        let (snapshot, loaded) = await Task { @concurrent in
            let snapshot = await myDayStats.execute(deviceId: deviceId, now: Date())
            let loaded = await graphSeries.execute(
                deviceId: deviceId,
                metric: .stress,
                range: range,
                now: now
            )
            return (snapshot, loaded)
        }.value
        guard !Task.isCancelled else { return }
        stressSamples = snapshot.stress.samples
        stressMarkers = snapshot.stress.markers
        series = loaded
    }

    /// Navigates to `date`, clamped to the 30-day navigation window
    /// (today at the next edge, the window start at the previous edge),
    /// and loads the day's content. A day without synced samples leaves
    /// the published state empty so the screen renders its empty states
    /// — never a fabricated value.
    func load(for date: Date) async {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: Date())
        selectedDate = min(max(day, navigationWindowStart), today)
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

    /// The selected day's stress samples.
    func samples(for date: Date) -> [MyDayStatsSnapshot.StressPoint] {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: date)
        let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        return stressSamples.filter { $0.timestamp >= day && $0.timestamp < nextDay }
    }

    /// Everything derived for the selected day from its samples.
    var dayStats: DayStats {
        deriveDayStats(samples: samples(for: selectedDate))
    }

    /// Derives everything for one day from its samples: each sample covers
    /// the time until the next one (the last sample covers 5 minutes);
    /// coverage longer than 15 minutes is unmeasurable time.
    func deriveDayStats(samples: [MyDayStatsSnapshot.StressPoint]) -> DayStats {
        var restDuration = 0.0
        var lowDuration = 0.0
        var mediumDuration = 0.0
        var highDuration = 0.0
        var unmeasurableDuration = 0.0
        for (index, sample) in samples.enumerated() {
            let coverage: TimeInterval
            if index + 1 < samples.count {
                coverage = samples[index + 1].timestamp.timeIntervalSince(sample.timestamp)
            } else {
                coverage = 5 * 60
            }
            if coverage > 15 * 60 {
                unmeasurableDuration += coverage
                continue
            }
            switch sample.value {
            case ...25:
                restDuration += coverage
            case 26...50:
                lowDuration += coverage
            case 51...75:
                mediumDuration += coverage
            default:
                highDuration += coverage
            }
        }
        let averageScore = samples.isEmpty
            ? nil
            : Int((Double(samples.reduce(0) { $0 + $1.value }) / Double(samples.count)).rounded())
        return DayStats(
            averageScore: averageScore,
            restDuration: restDuration,
            lowDuration: lowDuration,
            mediumDuration: mediumDuration,
            highDuration: highDuration,
            unmeasurableDuration: unmeasurableDuration
        )
    }

    /// The hero value: the selected day's average stress score, or an em
    /// dash.
    var stressValue: String {
        guard let score = dayStats.averageScore else { return "—" }
        return "\(score)"
    }

    /// The hero's status badge from the average via
    /// `StressCategoryMapper`: rest/low/medium/high map to good/info/
    /// warn/red tints so the badge agrees with the category label.
    var stressBadge: StatusBadge? {
        guard let score = dayStats.averageScore else { return nil }
        let tint: StatusBadge.Tint
        switch score {
        case ...25:
            tint = .good
        case 26...50:
            tint = .info
        case 51...75:
            tint = .warn
        default:
            tint = .accent(.heartRate)
        }
        return StatusBadge(text: StressCategoryMapper.label(for: score), tint: tint)
    }

    /// The selected day's samples as chart points for the banded bar
    /// chart (Q9).
    var dayChartPoints: [ChartPoint] {
        samples(for: selectedDate).map { ChartPoint(date: $0.timestamp, value: Double($0.value)) }
    }

    /// The activity markers within the selected day, for the day chart's
    /// timeline dots (AC-D7 — markers survive the redesign).
    var dayMarkers: [MyDayStatsSnapshot.ActivityMarker] {
        let calendar = Calendar.current
        return stressMarkers.filter { calendar.isDate($0.date, inSameDayAs: selectedDate) }
    }

    /// The day's takeaway naming the largest spike's time bucket, or nil
    /// without samples (section 6).
    var spikeTakeaway: String? {
        guard let peak = samples(for: selectedDate).max(by: { $0.value < $1.value }) else { return nil }
        return String(
            format: NSLocalizedString(
                "Stress peaked around %@.",
                comment: "Stress detail: largest spike's time bucket"
            ),
            DateFormatters.timeOfDay(peak.timestamp)
        )
    }

    // MARK: - StatRow derivations (Garmin ranges: Rest 0-25, Low 26-50, Medium 51-75, High 76-100)

    var restMinutesValue: String {
        DurationFormatters.detailed(dayStats.restDuration)
    }

    var lowMinutesValue: String {
        DurationFormatters.detailed(dayStats.lowDuration)
    }

    var mediumMinutesValue: String {
        DurationFormatters.detailed(dayStats.mediumDuration)
    }

    var highMinutesValue: String {
        DurationFormatters.detailed(dayStats.highDuration)
    }

    // MARK: - WEEK / MONTH / YEAR

    /// The bucketed series of the selected range as chart points.
    var rangePoints: [ChartPoint] {
        (series?.points ?? []).map { ChartPoint(date: $0.date, value: $0.value) }
    }

    /// The range card's value: the range's average stress score, or an
    /// em dash.
    var rangeValue: String {
        rangeAverageValue
    }

    var rangeMinValue: String {
        rangePoints.map(\.value).min().map { NumberFormatters.decimal0($0) } ?? "—"
    }

    var rangeAverageValue: String {
        let values = rangePoints.map(\.value)
        guard !values.isEmpty else { return "—" }
        return NumberFormatters.decimal0(values.reduce(0, +) / Double(values.count))
    }

    var rangeMaxValue: String {
        rangePoints.map(\.value).max().map { NumberFormatters.decimal0($0) } ?? "—"
    }

    /// The range card's label: "This week" / "This month" / "This year".
    var rangeLabel: String {
        switch selectedRange {
        case .week:
            return String(localized: "This week")
        case .month:
            return String(localized: "This month")
        case .year:
            return String(localized: "This year")
        case .day:
            return String(localized: "Today")
        }
    }
}
