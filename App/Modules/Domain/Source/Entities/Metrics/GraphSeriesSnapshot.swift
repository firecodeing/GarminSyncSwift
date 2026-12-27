import Foundation

/// Bucketed graph series for one metric and range, plus the extras a detail
/// surface needs. Missing data yields empty collections — values are never
/// fabricated.
public struct GraphSeriesSnapshot: Equatable, Sendable {
    /// A metric a graph series can be loaded for.
    public enum Metric: String, CaseIterable, Sendable {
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
    public struct Point: Equatable, Sendable {
        public let date: Date
        public let value: Double
    }

    /// Statistics of the window's raw samples, computed before any
    /// bucketing: the day's headline numbers keep reporting true sample
    /// extremes even when the plotted series degrades to hourly buckets.
    public struct RawStats: Equatable, Sendable {
        public let min: Double
        public let average: Double
        public let max: Double
        public let minDate: Date?
        public let maxDate: Date?
    }

    public let metric: Metric
    public let range: GraphRange
    /// Bucketed series ascending by date; empty when the range has no data.
    public let points: [Point]
    /// The range's total for the metric: the day's total in the day range,
    /// the sum of the daily bars in the week/month ranges, the sum of the
    /// monthly bars in the year range. Nil when the range has no data —
    /// never a fabricated 0. Computed by the use case, never by summing
    /// plotted cumulative curve points.
    public let totalValue: Double?
    /// Raw-sample statistics of the window (line metrics); nil when the
    /// window has no samples.
    public let rawStats: RawStats?
    /// Persisted HRV summary, for the baseline reference band (.hrv only).
    public let hrvSummary: MyDayStatsSnapshot.HrvSummary?
    /// Activity markers within the window (.stress only), for timeline dots.
    public let markers: [MyDayStatsSnapshot.ActivityMarker]
    /// Sleep sessions within the window (.sleep only), for the stacked bars.
    public let sleepSessions: [MyDayStatsSnapshot.SleepSession]
    /// Latest sleep session, for the day hypnogram header.
    public let latestSleepSession: MyDayStatsSnapshot.SleepSession?
    /// Stage events of the latest sleep session, for the day hypnogram.
    public let sleepStageEvents: [MyDayStatsSnapshot.SleepStageEvent]

    public init(
        metric: Metric,
        range: GraphRange,
        points: [Point] = [],
        totalValue: Double? = nil,
        rawStats: RawStats? = nil,
        hrvSummary: MyDayStatsSnapshot.HrvSummary? = nil,
        markers: [MyDayStatsSnapshot.ActivityMarker] = [],
        sleepSessions: [MyDayStatsSnapshot.SleepSession] = [],
        latestSleepSession: MyDayStatsSnapshot.SleepSession? = nil,
        sleepStageEvents: [MyDayStatsSnapshot.SleepStageEvent] = []
    ) {
        self.metric = metric
        self.range = range
        self.points = points
        self.totalValue = totalValue
        self.rawStats = rawStats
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
public typealias GraphSeriesLoader = (GraphSeriesSnapshot.Metric, GraphRange, Date) async -> GraphSeriesSnapshot?
