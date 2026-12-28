import Foundation
import Testing
@testable import Domain

/// Locks the pure heart-rate trend rules of the Heart Rate detail page:
/// the resting value and delta vs the previous day, the ±2 bpm
/// thresholds of the resting-vs-average takeaway and the 30-day slope,
/// the insight gate, and the peak zone classification.
struct HeartRateTrendComputerTests {
    private let calendar = Calendar.current
    private let today = Calendar.current.startOfDay(for: Date())

    private func snapshot(days: [(Date, Double)], average: Int? = nil) -> RestingHeartRateSnapshot {
        RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: average,
            days: days.map { ChartPoint(date: $0.0, value: $0.1) }
        )
    }

    // MARK: Resting value and delta

    @Test
    func restingValueFindsTheDayPoint() {
        let snap = snapshot(days: [(today, 61), (today.addingTimeInterval(-86_400), 64)])
        #expect(HeartRateTrendComputer.restingValue(snapshot: snap, on: today, calendar: calendar) == 61)
        #expect(
            HeartRateTrendComputer.restingValue(
                snapshot: snap,
                on: today.addingTimeInterval(-86_400),
                calendar: calendar
            )
                == 64
        )
    }

    @Test
    func restingValueIsNilForADayWithoutAPoint() {
        let snap = snapshot(days: [(today, 61)])
        #expect(
            HeartRateTrendComputer.restingValue(
                snapshot: snap,
                on: today.addingTimeInterval(-86_400),
                calendar: calendar
            )
                == nil
        )
    }

    @Test
    func restingDeltaComparesWithThePreviousCalendarDay() {
        let snap = snapshot(days: [(today, 58), (today.addingTimeInterval(-86_400), 61)])
        #expect(HeartRateTrendComputer.restingDelta(snapshot: snap, on: today, calendar: calendar) == -3)
    }

    @Test
    func restingDeltaIsNilWhenEitherDayIsMissing() {
        let snap = snapshot(days: [(today, 58)])
        #expect(HeartRateTrendComputer.restingDelta(snapshot: snap, on: today, calendar: calendar) == nil)
    }

    // MARK: Average direction (±2 bpm)

    @Test
    func averageDirectionAppliesTheTwoBpmThreshold() {
        #expect(HeartRateTrendComputer.averageDirection(value: 58, average: 61) == .lower)
        #expect(HeartRateTrendComputer.averageDirection(value: 59, average: 61) == .lower)
        #expect(HeartRateTrendComputer.averageDirection(value: 60, average: 61) == .inLine)
        #expect(HeartRateTrendComputer.averageDirection(value: 61, average: 61) == .inLine)
        #expect(HeartRateTrendComputer.averageDirection(value: 62, average: 61) == .inLine)
        #expect(HeartRateTrendComputer.averageDirection(value: 63, average: 61) == .higher)
    }

    // MARK: Slope direction (±2 bpm)

    @Test
    func slopeDirectionAppliesTheTwoBpmThreshold() {
        let down = (0..<30).map { ChartPoint(
            date: today.addingTimeInterval(TimeInterval($0 * 86_400)),
            value: 62 - Double($0)
        ) }
        #expect(HeartRateTrendComputer.slopeDirection(points: down) == .down)
        let up = (0..<30).map { ChartPoint(
            date: today.addingTimeInterval(TimeInterval($0 * 86_400)),
            value: 58 + Double($0)
        ) }
        #expect(HeartRateTrendComputer.slopeDirection(points: up) == .up)
        let flat = (0..<30).map { ChartPoint(date: today.addingTimeInterval(TimeInterval($0 * 86_400)), value: 60) }
        #expect(HeartRateTrendComputer.slopeDirection(points: flat) == .flat)
        // The ±2 bpm boundary counts as down/up.
        let boundaryDown = [
            ChartPoint(date: today, value: 60),
            ChartPoint(date: today.addingTimeInterval(86_400), value: 58),
        ]
        #expect(HeartRateTrendComputer.slopeDirection(points: boundaryDown) == .down)
        let boundaryUp = [
            ChartPoint(date: today, value: 60),
            ChartPoint(date: today.addingTimeInterval(86_400), value: 62),
        ]
        #expect(HeartRateTrendComputer.slopeDirection(points: boundaryUp) == .up)
    }

    @Test
    func slopeDirectionIsNilBelowTwoPoints() {
        #expect(HeartRateTrendComputer.slopeDirection(points: []) == nil)
        #expect(
            HeartRateTrendComputer.slopeDirection(points: [ChartPoint(date: today, value: 60)]) == nil
        )
    }

    // MARK: Insight gate

    @Test
    func insightSlopeDirectionRequiresSevenDaysAndTwoBpm() {
        let short = (0..<6).map { ChartPoint(
            date: today.addingTimeInterval(TimeInterval($0 * 86_400)),
            value: 70 - Double($0)
        ) }
        #expect(HeartRateTrendComputer.insightSlopeDirection(points: short) == nil)
        let flat = (0..<30).map { ChartPoint(date: today.addingTimeInterval(TimeInterval($0 * 86_400)), value: 60) }
        #expect(HeartRateTrendComputer.insightSlopeDirection(points: flat) == nil)
        let down = (0..<30).map { ChartPoint(
            date: today.addingTimeInterval(TimeInterval($0 * 86_400)),
            value: 64 - Double($0) / 2
        ) }
        #expect(HeartRateTrendComputer.insightSlopeDirection(points: down) == .down)
        let up = (0..<30).map { ChartPoint(
            date: today.addingTimeInterval(TimeInterval($0 * 86_400)),
            value: 56 + Double($0) / 2
        ) }
        #expect(HeartRateTrendComputer.insightSlopeDirection(points: up) == .up)
    }

    // MARK: Peak zone

    @Test
    func peakZoneClassifiesUnderTheGivenBoundaries() {
        #expect(HeartRateTrendComputer.peakZone(value: 142, boundaries: .design) == .high)
        #expect(HeartRateTrendComputer.peakZone(value: 95, boundaries: .design) == .moderate)
    }
}
