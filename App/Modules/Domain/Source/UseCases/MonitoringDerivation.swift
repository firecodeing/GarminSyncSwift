import Foundation

/// The ONE shared component that interprets raw monitoring rows.
///
/// Garmin FIT monitoring records carry CUMULATIVE per-day per-activity-
/// bucket counters: each record re-states its activity bucket's running
/// total since midnight. Summing the day's records (the pre-fix behavior)
/// inflates the totals — e.g. a day whose true total is 2830 steps sums
/// to 312704. The widget already took the day's max; this component makes
/// that semantics the single shared derivation used by the app
/// repository, the widget repository and the graphs, so they can never
/// diverge again.
///
/// Semantics (Gadgetbridge's activitySamplesPerTimestamp, per the
/// confirmed decisions):
/// 1. Records are processed by timestamp ascending (stable for ties).
/// 2. Each record updates its activity bucket's map with the values it
///    carries; a bucket that has not yet reported a metric contributes
///    nothing for that metric. The bucket maps reset at each calendar-day
///    boundary (the counters reset at midnight).
/// 3. At each timestamp ONE derived point is emitted: for each metric,
///    the sum across buckets of each bucket's current value.
/// 4. A derived value of 0 is no-data (zero-cycle records) and is mapped
///    to nil for that metric — never plotted, never counted; gaps stay
///    gaps. A timestamp whose derived point carries no value at all
///    produces no point.
/// 5. Daily totals are, per calendar day and metric, the MAX of the day's
///    non-nil derived values (equal to the last value under non-decreasing
///    counters; max tolerates mid-day counter resets). A day with no
///    non-nil value for any totalled metric is omitted.
///
/// Pure, Sendable and dependency-free; heart rate is deliberately not
/// part of the derivation (it stays a per-interval quantity).
public enum MonitoringDerivation {
    /// The cumulative metrics of the derivation, per raw record.
    private struct BucketValues {
        var steps: Int?
        var calories: Double?
        var activeCalories: Int?
        var moderateMinutes: Int?
        var vigorousMinutes: Int?
        var distance: Double?
        var ascent: Double?
        var descent: Double?
        var activeTime: Double?
    }

    /// Derives the per-timestamp cumulative points from raw stored rows,
    /// ascending by timestamp. Zero derived values are nil'ed per metric
    /// (no-data); timestamps whose point carries no value produce no
    /// point, so gaps stay gaps.
    public static func derivePoints(
        from records: [MonitoringRawSample],
        calendar: Calendar = .current
    ) -> [ActivitySamplePoint] {
        // Stable ascending sort: the original order breaks timestamp ties.
        let sorted = records.enumerated().sorted { lhs, rhs in
            if lhs.element.timestamp == rhs.element.timestamp {
                return lhs.offset < rhs.offset
            }
            return lhs.element.timestamp < rhs.element.timestamp
        }.map(\.element)

        var points: [ActivitySamplePoint] = []
        var buckets: [Int?: BucketValues] = [:]
        var currentDay: Date?
        var index = 0
        while index < sorted.count {
            let timestamp = sorted[index].timestamp
            // One derived point per timestamp: apply every record of the
            // timestamp group to the bucket maps first.
            var group: [MonitoringRawSample] = []
            while index < sorted.count && sorted[index].timestamp == timestamp {
                group.append(sorted[index])
                index += 1
            }
            let day = calendar.startOfDay(for: timestamp)
            if day != currentDay {
                // The counters reset at midnight: a new day starts with
                // empty bucket maps so no previous day's value leaks in.
                buckets = [:]
                currentDay = day
            }
            for record in group {
                var values = buckets[record.activityType] ?? BucketValues()
                if let value = record.steps { values.steps = value }
                if let value = record.calories { values.calories = value }
                if let value = record.activeCalories { values.activeCalories = value }
                if let value = record.moderateMinutes { values.moderateMinutes = value }
                if let value = record.vigorousMinutes { values.vigorousMinutes = value }
                if let value = record.distance { values.distance = value }
                if let value = record.ascent { values.ascent = value }
                if let value = record.descent { values.descent = value }
                if let value = record.activeTime { values.activeTime = value }
                buckets[record.activityType] = values
            }
            let point = ActivitySamplePoint(
                timestamp: timestamp,
                steps: nonZero(sumAcrossBuckets(buckets.values.compactMap(\.steps))),
                calories: nonZero(sumAcrossBuckets(buckets.values.compactMap(\.calories))),
                activeCalories: nonZero(sumAcrossBuckets(buckets.values.compactMap(\.activeCalories))),
                moderateMinutes: nonZero(sumAcrossBuckets(buckets.values.compactMap(\.moderateMinutes))),
                vigorousMinutes: nonZero(sumAcrossBuckets(buckets.values.compactMap(\.vigorousMinutes))),
                distance: nonZero(sumAcrossBuckets(buckets.values.compactMap(\.distance))),
                ascent: nonZero(sumAcrossBuckets(buckets.values.compactMap(\.ascent))),
                descent: nonZero(sumAcrossBuckets(buckets.values.compactMap(\.descent))),
                activeTime: nonZero(sumAcrossBuckets(buckets.values.compactMap(\.activeTime)))
            )
            if point.hasValues {
                points.append(point)
            }
        }
        return points
    }

    /// Derives the per-calendar-day activity totals from raw stored rows:
    /// per day and metric, the MAX of the day's non-nil derived values.
    /// Days with no non-nil value for any totalled metric are omitted.
    public static func dailyTotals(
        from records: [MonitoringRawSample],
        calendar: Calendar = .current
    ) -> [DailyActivityTotal] {
        let points = derivePoints(from: records, calendar: calendar)
        var pointsByDay: [Date: [ActivitySamplePoint]] = [:]
        for point in points {
            pointsByDay[calendar.startOfDay(for: point.timestamp), default: []].append(point)
        }
        return pointsByDay.keys.sorted().compactMap { day in
            guard let dayPoints = pointsByDay[day] else { return nil }
            let steps = dayPoints.compactMap(\.steps).max()
            let calories = dayPoints.compactMap(\.calories).max()
            let activeCalories = dayPoints.compactMap(\.activeCalories).max()
            let moderateMinutes = dayPoints.compactMap(\.moderateMinutes).max()
            let vigorousMinutes = dayPoints.compactMap(\.vigorousMinutes).max()
            let distance = dayPoints.compactMap(\.distance).max()
            let ascent = dayPoints.compactMap(\.ascent).max()
            guard
                steps != nil || calories != nil || activeCalories != nil
                || moderateMinutes != nil || vigorousMinutes != nil
                || distance != nil || ascent != nil else { return nil }
            return DailyActivityTotal(
                date: day,
                steps: steps,
                calories: calories,
                activeCalories: activeCalories.map { Double($0) },
                moderateMinutes: moderateMinutes,
                vigorousMinutes: vigorousMinutes,
                distance: distance,
                ascent: ascent
            )
        }
    }

    /// The cross-bucket sum of one metric at a timestamp: nil when no
    /// bucket has reported the metric yet.
    private static func sumAcrossBuckets<T: Numeric>(_ values: [T]) -> T? {
        values.isEmpty ? nil : values.reduce(.zero, +)
    }

    /// The no-data mapping of D2: a derived value of 0 means the metric
    /// has not reported a real value yet — nil, never a plotted zero.
    private static func nonZero<T: Numeric & Equatable>(_ value: T?) -> T? {
        guard let value, value != .zero else { return nil }
        return value
    }
}
