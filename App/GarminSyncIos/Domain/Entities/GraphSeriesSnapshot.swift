import Foundation

/// Bucketed graph series for one metric and range, plus the extras a detail
/// surface needs. Missing data yields empty collections — values are never
/// fabricated.
struct GraphSeriesSnapshot: Equatable, Sendable {
    /// A metric a graph series can be loaded for.
    enum Metric: String, CaseIterable, Sendable {
        case heartRate
        case bodyBattery
        case hrv
        case stress
        case steps
        case calories
        case activeCalories
        case intensiveMinutes
        case sleep
    }

    /// One bucketed point: the bucket start date and its aggregated value.
    struct Point: Equatable, Sendable {
        let date: Date
        let value: Double
    }

    let metric: Metric
    let range: GraphRange
    /// Bucketed series ascending by date; empty when the range has no data.
    let points: [Point]
    /// Persisted HRV summary, for the baseline reference band (.hrv only).
    let hrvSummary: MyDayStatsSnapshot.HrvSummary?
    /// Activity markers within the window (.stress only), for timeline dots.
    let markers: [MyDayStatsSnapshot.ActivityMarker]
    /// Sleep sessions within the window (.sleep only), for the stacked bars.
    let sleepSessions: [MyDayStatsSnapshot.SleepSession]
    /// Latest sleep session, for the day hypnogram header.
    let latestSleepSession: MyDayStatsSnapshot.SleepSession?
    /// Stage events of the latest sleep session, for the day hypnogram.
    let sleepStageEvents: [MyDayStatsSnapshot.SleepStageEvent]

    init(
        metric: Metric,
        range: GraphRange,
        points: [Point] = [],
        hrvSummary: MyDayStatsSnapshot.HrvSummary? = nil,
        markers: [MyDayStatsSnapshot.ActivityMarker] = [],
        sleepSessions: [MyDayStatsSnapshot.SleepSession] = [],
        latestSleepSession: MyDayStatsSnapshot.SleepSession? = nil,
        sleepStageEvents: [MyDayStatsSnapshot.SleepStageEvent] = []
    ) {
        self.metric = metric
        self.range = range
        self.points = points
        self.hrvSummary = hrvSummary
        self.markers = markers
        self.sleepSessions = sleepSessions
        self.latestSleepSession = latestSleepSession
        self.sleepStageEvents = sleepStageEvents
    }
}

/// Async loader for a bucketed graph series, injected into the detail views
/// by the dashboard and backed by the device view model's GraphSeries use
/// case. The date parameter anchors the range window (the stress detail
/// passes the end of the navigated day).
typealias GraphSeriesLoader = (GraphSeriesSnapshot.Metric, GraphRange, Date) async -> GraphSeriesSnapshot?
