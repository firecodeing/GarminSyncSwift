import Foundation
import Testing
@testable import Domain

/// Tests of the ONE shared read-time derivation of the raw cumulative
/// monitoring rows (Garmin FIT monitoring records carry cumulative per-day
/// per-activity-bucket counters).
struct MonitoringDerivationTests {
    private let calendar = Calendar.current

    /// A fixed day (start of today in the test calendar).
    private var day: Date {
        calendar.startOfDay(for: Date())
    }

    private func at(_ day: Date, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(byAdding: .hour, value: hour, to: day.addingTimeInterval(TimeInterval(minute * 60)))
            ?? day
    }

    // MARK: - Cumulative rise within a day

    @Test
    func cumulativeRiseWithinADayYieldsDayMaxNotSum() {
        let records = [
            MonitoringRawSample(timestamp: at(day, 10), activityType: nil, steps: 100),
            MonitoringRawSample(timestamp: at(day, 11), activityType: nil, steps: 250),
            MonitoringRawSample(timestamp: at(day, 12), activityType: nil, steps: 400),
        ]

        let points = MonitoringDerivation.derivePoints(from: records, calendar: calendar)
        #expect(points.map(\.steps) == [100, 250, 400])

        let totals = MonitoringDerivation.dailyTotals(from: records, calendar: calendar)
        #expect(totals.count == 1)
        // The day's total is the MAX of the day's derived values (the
        // last cumulative value), never the sum of the records (750).
        #expect(totals[0].steps == 400)
    }

    // MARK: - Same-timestamp multi-bucket records

    @Test
    func sameTimestampMultiBucketRecordsSumAcrossBuckets() {
        // The fixture case: 13:06 carries steps 2729 (bucket 6), 101
        // (bucket 1) and 0 (bucket 0, a zero-cycle record) in three
        // distinct buckets — the derived point is 2830, the true total.
        let timestamp = at(day, 13, 6)
        let records = [
            MonitoringRawSample(timestamp: timestamp, activityType: 6, steps: 2729),
            MonitoringRawSample(timestamp: timestamp, activityType: 1, steps: 101),
            MonitoringRawSample(timestamp: timestamp, activityType: 0, steps: 0),
        ]

        let points = MonitoringDerivation.derivePoints(from: records, calendar: calendar)
        #expect(points.count == 1)
        #expect(points[0].timestamp == timestamp)
        #expect(points[0].steps == 2830)

        let totals = MonitoringDerivation.dailyTotals(from: records, calendar: calendar)
        #expect(totals.count == 1)
        #expect(totals[0].steps == 2830)
    }

    @Test
    func bucketLastReportedEarlierContributesItsLatestValue() {
        let records = [
            MonitoringRawSample(timestamp: at(day, 10), activityType: 6, steps: 100),
            MonitoringRawSample(timestamp: at(day, 11), activityType: 1, steps: 50),
            // A record carrying no cumulative value at all (e.g. a
            // heart-rate-only row): the buckets keep their latest values.
            MonitoringRawSample(timestamp: at(day, 12), activityType: nil),
        ]

        let points = MonitoringDerivation.derivePoints(from: records, calendar: calendar)
        #expect(points.count == 3)
        #expect(points[2].timestamp == at(day, 12))
        // 100 (bucket 6, last reported at 10:00) + 50 (bucket 1, 11:00).
        #expect(points[2].steps == 150)
    }

    @Test
    func laterRecordUpdatesOnlyItsOwnBucket() {
        let records = [
            MonitoringRawSample(timestamp: at(day, 10), activityType: 6, steps: 100),
            MonitoringRawSample(timestamp: at(day, 11), activityType: 6, steps: 250),
            MonitoringRawSample(timestamp: at(day, 12), activityType: 1, steps: 50),
        ]

        let points = MonitoringDerivation.derivePoints(from: records, calendar: calendar)
        #expect(points.map(\.steps) == [100, 250, 300])
    }

    // MARK: - Zero-cycle records (no-data, never plotted)

    @Test
    func zeroCycleRecordAloneProducesNoPoint() {
        // A timestamp whose only record is a zero-cycle record: the
        // derived value is 0 = no-data, mapped to nil, so no point is
        // emitted — the graph shows a gap.
        let records = [
            MonitoringRawSample(timestamp: at(day, 9), activityType: 0, steps: 0),
        ]

        #expect(MonitoringDerivation.derivePoints(from: records, calendar: calendar).isEmpty)
        #expect(MonitoringDerivation.dailyTotals(from: records, calendar: calendar).isEmpty)
    }

    @Test
    func zeroCycleRecordContributesNothingToAMixedTimestamp() {
        // At a timestamp where another bucket already reports a real
        // value, the zero-cycle record adds 0 and is not plotted as a
        // zero point.
        let timestamp = at(day, 9)
        let records = [
            MonitoringRawSample(timestamp: timestamp, activityType: 0, steps: 0),
            MonitoringRawSample(timestamp: timestamp, activityType: 6, steps: 336),
        ]

        let points = MonitoringDerivation.derivePoints(from: records, calendar: calendar)
        #expect(points.count == 1)
        #expect(points[0].steps == 336)
        #expect(points[0].steps != 0)
    }

    @Test
    func allZeroDayProducesNoTotal() {
        let records = [
            MonitoringRawSample(timestamp: at(day, 9), activityType: 0, steps: 0),
            MonitoringRawSample(timestamp: at(day, 10), activityType: 0, steps: 0),
        ]

        #expect(MonitoringDerivation.dailyTotals(from: records, calendar: calendar).isEmpty)
    }

    @Test
    func dayWithRecordsButNoValuesIsOmitted() {
        let records = [
            MonitoringRawSample(timestamp: at(day, 9), activityType: nil),
        ]

        #expect(MonitoringDerivation.derivePoints(from: records, calendar: calendar).isEmpty)
        #expect(MonitoringDerivation.dailyTotals(from: records, calendar: calendar).isEmpty)
    }

    // MARK: - Midnight reset

    @Test
    func midnightResetStartsFreshBucketMaps() {
        let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        let records = [
            MonitoringRawSample(timestamp: at(day, 23), activityType: 6, steps: 2729),
            // The counter resets at midnight: the new day's first record
            // of the same bucket re-states a fresh cumulative value.
            MonitoringRawSample(timestamp: at(nextDay, 0, 30), activityType: 6, steps: 50),
        ]

        let points = MonitoringDerivation.derivePoints(from: records, calendar: calendar)
        #expect(points.count == 2)
        #expect(points[0].steps == 2729)
        // No cross-day leakage: the new day's point is 50, not 2779.
        #expect(points[1].steps == 50)

        let totals = MonitoringDerivation.dailyTotals(from: records, calendar: calendar)
        #expect(totals.count == 2)
        #expect(totals[0].date == day)
        #expect(totals[0].steps == 2729)
        #expect(totals[1].date == nextDay)
        #expect(totals[1].steps == 50)
    }

    // MARK: - Per-metric daily maxima

    @Test
    func dailyTotalsTakeTheMaxPerMetricIndependently() throws {
        let records = [
            MonitoringRawSample(
                timestamp: at(day, 10), activityType: nil,
                steps: 100, calories: 300, activeCalories: 50,
                moderateMinutes: 10, vigorousMinutes: 2,
                distance: 500, ascent: 20
            ),
            MonitoringRawSample(
                timestamp: at(day, 12), activityType: nil,
                steps: 400, calories: 250, activeCalories: 80,
                moderateMinutes: 25, vigorousMinutes: 5,
                distance: 900, ascent: 45
            ),
        ]

        let totals = MonitoringDerivation.dailyTotals(from: records, calendar: calendar)
        #expect(totals.count == 1)
        let total = try #require(totals.first)
        #expect(total.steps == 400)
        #expect(total.calories == 300)
        #expect(total.activeCalories == 80)
        #expect(total.moderateMinutes == 25)
        #expect(total.vigorousMinutes == 5)
        #expect(total.distance == 900)
        #expect(total.ascent == 45)
    }

    @Test
    func pointsAreAscendingAndStableForTies() {
        let records = [
            MonitoringRawSample(timestamp: at(day, 12), activityType: 6, steps: 400),
            MonitoringRawSample(timestamp: at(day, 10), activityType: 6, steps: 100),
            MonitoringRawSample(timestamp: at(day, 10), activityType: 1, steps: 50),
        ]

        let points = MonitoringDerivation.derivePoints(from: records, calendar: calendar)
        #expect(points.map(\.timestamp) == [at(day, 10), at(day, 12)])
        // The 10:00 point sums both buckets: 100 + 50.
        #expect(points[0].steps == 150)
        // At 12:00 bucket 6 re-states 400 while bucket 1's latest (50,
        // from 10:00) still counts: 400 + 50.
        #expect(points[1].steps == 450)
    }
}
