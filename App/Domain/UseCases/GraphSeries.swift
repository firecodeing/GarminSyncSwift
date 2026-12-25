import Foundation

// sourcery: AutoMockable
public protocol GraphSeriesUseCaseProtocol: Sendable {
    /// Loads the bucketed series for one metric and range. Missing data
    /// yields empty collections — values are never fabricated.
    func execute(
        deviceId: String,
        metric: GraphSeriesSnapshot.Metric,
        range: GraphRange,
        now: Date
    ) async -> GraphSeriesSnapshot
}

/// Composes the existing range-capable repositories into per-range graph
/// series: windowing, bucketing and aggregation live here so the detail
/// views only render. Bucketing rules: the day range keeps raw samples
/// (aggregated into hourly buckets past the raw threshold), the week range
/// uses hourly buckets, the month range uses daily buckets, and the year
/// range uses daily buckets for line metrics and monthly aggregates for
/// bar metrics.
///
/// Not Main-actor-isolated: bucketing and aggregation run on the caller's
/// executor — presentation invokes `execute` from a `Task { @concurrent }`
/// scope so opening a month or year chart never buckets thousands of
/// samples on the Main actor.
public struct GraphSeries: GraphSeriesUseCaseProtocol {
    /// Raw sample counts above this aggregate into buckets instead of
    /// plotting raw points.
    private static let rawPointThreshold = 500

    private let healthStatsRepository: any HealthStatsRepository
    private let myDayStatsRepository: any MyDayStatsRepository

    public init(
        healthStatsRepository: any HealthStatsRepository,
        myDayStatsRepository: any MyDayStatsRepository
    ) {
        self.healthStatsRepository = healthStatsRepository
        self.myDayStatsRepository = myDayStatsRepository
    }

    public func execute(
        deviceId: String,
        metric: GraphSeriesSnapshot.Metric,
        range: GraphRange,
        now: Date
    ) async -> GraphSeriesSnapshot {
        let start = range.startDate(now: now)
        switch metric {
        case .heartRate:
            let samples = await healthStatsRepository.heartRateHistory(deviceId: deviceId, since: start)
                .filter { $0.timestamp >= start && $0.timestamp <= now }
                .sorted { $0.timestamp < $1.timestamp }
                .map { GraphSample(date: $0.timestamp, value: Double($0.heartRate)) }
            return lineSnapshot(metric: .heartRate, range: range, samples: samples)
        case .bodyBattery:
            let samples = await myDayStatsRepository.bodyBatterySamples(deviceId: deviceId, since: start)
                .filter { $0.timestamp >= start && $0.timestamp <= now }
                .sorted { $0.timestamp < $1.timestamp }
                .map { GraphSample(date: $0.timestamp, value: Double($0.level)) }
            return lineSnapshot(metric: .bodyBattery, range: range, samples: samples)
        case .hrv:
            let samples = await myDayStatsRepository.hrvSamples(deviceId: deviceId, since: start)
                .filter { $0.timestamp >= start && $0.timestamp <= now }
                .sorted { $0.timestamp < $1.timestamp }
                .map { GraphSample(date: $0.timestamp, value: $0.value) }
            let summary = await myDayStatsRepository.latestHrvSummary(deviceId: deviceId)
            return lineSnapshot(metric: .hrv, range: range, samples: samples, hrvSummary: summary)
        case .stress:
            return await stressSnapshot(deviceId: deviceId, range: range, start: start, now: now)
        case .steps, .calories, .activeCalories, .intensiveMinutes:
            return await activitySnapshot(deviceId: deviceId, metric: metric, range: range, start: start, now: now)
        case .sleep:
            return await sleepSnapshot(deviceId: deviceId, range: range, start: start)
        }
    }

    // MARK: - Line metrics (heart rate, body battery, HRV)

    /// Line series snapshot: raw samples for the day range below the raw
    /// threshold, hourly buckets for the day (past the threshold) and week,
    /// daily buckets for the month and year. Values are bucket averages.
    private func lineSnapshot(
        metric: GraphSeriesSnapshot.Metric,
        range: GraphRange,
        samples: [GraphSample],
        hrvSummary: MyDayStatsSnapshot.HrvSummary? = nil
    ) -> GraphSeriesSnapshot {
        GraphSeriesSnapshot(
            metric: metric,
            range: range,
            points: aggregate(
                samples,
                unit: lineUnit(for: range, rawCount: samples.count),
                aggregation: .average
            ),
            rawStats: Self.rawStats(of: samples),
            hrvSummary: hrvSummary
        )
    }

    /// True sample statistics of the window, independent of the plotted
    /// series' bucketing: min/average/max of the raw samples plus the dates
    /// of the extremes, so a heavy day that plots hourly buckets still
    /// reports its real peak and low. Nil without samples.
    private static func rawStats(of samples: [GraphSample]) -> GraphSeriesSnapshot.RawStats? {
        guard !samples.isEmpty else { return nil }
        let values = samples.map(\.value)
        guard let minValue = values.min(), let maxValue = values.max() else { return nil }
        return GraphSeriesSnapshot.RawStats(
            min: minValue,
            average: values.reduce(0, +) / Double(values.count),
            max: maxValue,
            minDate: samples.first(where: { $0.value == minValue })?.date,
            maxDate: samples.first(where: { $0.value == maxValue })?.date
        )
    }

    /// Bucket granularity for the line metrics.
    private func lineUnit(for range: GraphRange, rawCount: Int) -> BucketUnit {
        switch range {
        case .day:
            return rawCount > Self.rawPointThreshold ? .hour : .raw
        case .week:
            return .hour
        case .month, .year:
            return .day
        }
    }

    // MARK: - Stress

    /// Stress bar series: hourly averages for the day range (the 24 hourly
    /// bars of the anchored day), daily averages for the week and month,
    /// monthly averages for the year, plus the activity markers of the
    /// window for the timeline dots.
    private func stressSnapshot(
        deviceId: String,
        range: GraphRange,
        start: Date,
        now: Date
    ) async -> GraphSeriesSnapshot {
        let samples = await myDayStatsRepository.stressSamples(deviceId: deviceId, from: start, to: now)
            .filter { $0.timestamp >= start && $0.timestamp <= now }
            .sorted { $0.timestamp < $1.timestamp }
            .map { GraphSample(date: $0.timestamp, value: Double($0.value)) }
        let markers = await myDayStatsRepository.activityMarkers(deviceId: deviceId, from: start, to: now)
        let unit: BucketUnit
        switch range {
        case .day:
            unit = .hour
        case .week, .month:
            unit = .day
        case .year:
            unit = .month
        }
        return GraphSeriesSnapshot(
            metric: .stress,
            range: range,
            points: aggregate(samples, unit: unit, aggregation: .average),
            markers: markers.filter { $0.date >= start && $0.date <= now }
        )
    }

    // MARK: - Activity totals (steps, calories, active calories, intensive minutes)

    /// Activity bar series from the persisted daily totals. The day range
    /// shows today's single total (no hourly activity data is persisted, so
    /// no hourly breakdown is fabricated), the week and month ranges show
    /// the daily bars, and the year range shows monthly sums.
    private func activitySnapshot(
        deviceId: String,
        metric: GraphSeriesSnapshot.Metric,
        range: GraphRange,
        start: Date,
        now: Date
    ) async -> GraphSeriesSnapshot {
        let totals = await healthStatsRepository.dailyActivityTotals(deviceId: deviceId, since: start)
            .filter { $0.date >= start && $0.date <= now }
            .sorted { $0.date < $1.date }
        let points: [GraphSeriesSnapshot.Point]
        switch range {
        case .day:
            let today = Calendar.current.startOfDay(for: now)
            points = totals.filter { $0.date == today }.compactMap { total in
                activityValue(for: metric, of: total).map {
                    GraphSeriesSnapshot.Point(date: today, value: $0)
                }
            }
        case .week, .month:
            points = totals.compactMap { total in
                activityValue(for: metric, of: total).map {
                    GraphSeriesSnapshot.Point(date: total.date, value: $0)
                }
            }
        case .year:
            points = monthlyActivitySums(totals, metric: metric)
        }
        return GraphSeriesSnapshot(metric: metric, range: range, points: points)
    }

    /// The persisted value of one daily total for the metric, or nil when
    /// the day carries no value for it.
    private func activityValue(
        for metric: GraphSeriesSnapshot.Metric,
        of total: DailyActivityTotal
    ) -> Double? {
        switch metric {
        case .steps:
            return total.steps.map { Double($0) }
        case .calories:
            return total.calories
        case .activeCalories:
            return total.activeCalories
        case .intensiveMinutes:
            if total.moderateMinutes == nil && total.vigorousMinutes == nil {
                return nil
            }
            return Double((total.moderateMinutes ?? 0) + (total.vigorousMinutes ?? 0))
        default:
            return nil
        }
    }

    /// Sums the daily totals per calendar month for the year range (12
    /// bars). Months with no value for the metric are skipped, never
    /// fabricated.
    private func monthlyActivitySums(
        _ totals: [DailyActivityTotal],
        metric: GraphSeriesSnapshot.Metric
    ) -> [GraphSeriesSnapshot.Point] {
        let calendar = Calendar.current
        var sums: [Date: Double] = [:]
        for total in totals {
            guard let value = activityValue(for: metric, of: total) else { continue }
            let components = calendar.dateComponents([.year, .month], from: total.date)
            guard let month = calendar.date(from: components) else { continue }
            sums[month, default: 0] += value
        }
        return sums.keys.sorted().map { month in
            GraphSeriesSnapshot.Point(date: month, value: sums[month] ?? 0)
        }
    }

    // MARK: - Sleep

    /// Sleep snapshot: the sessions within the range window for the stacked
    /// bars, plus the latest session and its stage events for the day
    /// hypnogram.
    private func sleepSnapshot(
        deviceId: String,
        range: GraphRange,
        start: Date
    ) async -> GraphSeriesSnapshot {
        let sessions = await myDayStatsRepository.recentSleepSessions(deviceId: deviceId, since: start)
            .filter { $0.startDate >= start }
            .sorted { $0.startDate < $1.startDate }
        let latest = await myDayStatsRepository.latestSleepSession(deviceId: deviceId)
        var stageEvents: [MyDayStatsSnapshot.SleepStageEvent] = []
        if let latest {
            stageEvents = await myDayStatsRepository.sleepStageEvents(deviceId: deviceId, session: latest)
        }
        return GraphSeriesSnapshot(
            metric: .sleep,
            range: range,
            sleepSessions: sessions,
            latestSleepSession: latest,
            sleepStageEvents: stageEvents
        )
    }

    // MARK: - Bucketing

    /// How the values inside one bucket are aggregated.
    private enum Aggregation {
        case average
        case sum
    }

    /// Bucket granularity; `.raw` keeps the samples unchanged.
    private enum BucketUnit {
        case raw
        case hour
        case day
        case month
    }

    /// A raw (date, value) sample awaiting bucketing.
    private struct GraphSample {
        let date: Date
        let value: Double
    }

    /// Aggregates raw samples into buckets of the given granularity,
    /// ascending by bucket start. `.raw` returns the samples unchanged.
    private func aggregate(
        _ samples: [GraphSample],
        unit: BucketUnit,
        aggregation: Aggregation
    ) -> [GraphSeriesSnapshot.Point] {
        guard unit != .raw else {
            return samples.map { GraphSeriesSnapshot.Point(date: $0.date, value: $0.value) }
        }
        let calendar = Calendar.current
        var buckets: [Date: [Double]] = [:]
        for sample in samples {
            let key = bucketStart(for: sample.date, unit: unit, calendar: calendar)
            buckets[key, default: []].append(sample.value)
        }
        return buckets.keys.sorted().compactMap { key in
            guard let values = buckets[key] else { return nil }
            let value: Double
            switch aggregation {
            case .average:
                value = values.reduce(0, +) / Double(values.count)
            case .sum:
                value = values.reduce(0, +)
            }
            return GraphSeriesSnapshot.Point(date: key, value: value)
        }
    }

    /// Start of the bucket containing `date` for the given granularity.
    private func bucketStart(for date: Date, unit: BucketUnit, calendar: Calendar) -> Date {
        switch unit {
        case .raw:
            return date
        case .hour:
            let components = calendar.dateComponents([.year, .month, .day, .hour], from: date)
            return calendar.date(from: components) ?? date
        case .day:
            return calendar.startOfDay(for: date)
        case .month:
            let components = calendar.dateComponents([.year, .month], from: date)
            return calendar.date(from: components) ?? date
        }
    }
}
