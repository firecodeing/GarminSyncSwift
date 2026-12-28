import Foundation
import Testing
@testable import Domain

/// Locks the pure dashboard metric rules: the body-battery
/// charge/drain trend and overnight-high drop, the stress peak of the
/// day, and the HRV balance zone against the persisted baseline.
struct DashboardMetricComputerTests {
    private let calendar = Calendar.current
    private let today = Calendar.current.startOfDay(for: Date())

    private func day(_ offsetDays: Int) -> Date {
        calendar.date(byAdding: .day, value: offsetDays, to: today) ?? today
    }

    private func battery(_ samples: [(Date, Int)]) -> [MyDayStatsSnapshot.BodyBatteryPoint] {
        samples.map { MyDayStatsSnapshot.BodyBatteryPoint(timestamp: $0.0, level: $0.1) }
    }

    private func stress(_ samples: [(Date, Int)]) -> [MyDayStatsSnapshot.StressPoint] {
        samples.map { MyDayStatsSnapshot.StressPoint(timestamp: $0.0, value: $0.1) }
    }

    // MARK: Body-battery trend

    @Test
    func bodyBatteryTrendChargesWhenTheLastSampleRises() {
        let samples = battery([(day(0).addingTimeInterval(3_600), 40), (day(0).addingTimeInterval(7_200), 55)])
        #expect(DashboardMetricComputer
            .bodyBatteryTrend(samples: samples, calendar: calendar, today: today) == .charging)
    }

    @Test
    func bodyBatteryTrendDrainsWhenTheLastSampleFalls() {
        let samples = battery([(day(0).addingTimeInterval(3_600), 80), (day(0).addingTimeInterval(7_200), 55)])
        #expect(DashboardMetricComputer
            .bodyBatteryTrend(samples: samples, calendar: calendar, today: today) == .draining)
    }

    @Test
    func bodyBatteryTrendIsFlatWhenTheDayDoesNotMove() {
        let samples = battery([(day(0).addingTimeInterval(3_600), 55), (day(0).addingTimeInterval(7_200), 55)])
        #expect(DashboardMetricComputer.bodyBatteryTrend(samples: samples, calendar: calendar, today: today) == .flat)
    }

    @Test
    func bodyBatteryTrendIsNilWithFewerThanTwoSamplesOfTheDay() {
        #expect(
            DashboardMetricComputer.bodyBatteryTrend(samples: [], calendar: calendar, today: today) == nil
        )
        let one = battery([(day(0).addingTimeInterval(3_600), 55)])
        #expect(
            DashboardMetricComputer.bodyBatteryTrend(samples: one, calendar: calendar, today: today) == nil
        )
    }

    @Test
    func bodyBatteryTrendIgnoresSamplesOfOtherDays() {
        let samples = battery([
            (day(-1).addingTimeInterval(3_600), 90),
            (day(0).addingTimeInterval(3_600), 40),
            (day(0).addingTimeInterval(7_200), 55),
        ])
        #expect(DashboardMetricComputer
            .bodyBatteryTrend(samples: samples, calendar: calendar, today: today) == .charging)
    }

    // MARK: Overnight-high drop

    @Test
    func overnightDropReportsTheHighAndCurrentWhenDraining() throws {
        let samples = battery([
            (day(0).addingTimeInterval(3_600), 95),
            (day(0).addingTimeInterval(7_200), 80),
            (day(0).addingTimeInterval(10_800), 55),
        ])
        let drop = try #require(
            DashboardMetricComputer.bodyBatteryOvernightDrop(samples: samples, calendar: calendar, today: today)
        )
        #expect(drop.high == 95)
        #expect(drop.current == 55)
    }

    @Test
    func overnightDropIsNilWhenNotDraining() {
        let rising = battery([(day(0).addingTimeInterval(3_600), 40), (day(0).addingTimeInterval(7_200), 55)])
        #expect(
            DashboardMetricComputer.bodyBatteryOvernightDrop(samples: rising, calendar: calendar, today: today) == nil
        )
        #expect(
            DashboardMetricComputer.bodyBatteryOvernightDrop(samples: [], calendar: calendar, today: today) == nil
        )
    }

    // MARK: Stress peak

    @Test
    func stressPeakIsTheLargestSampleOfTheDay() throws {
        let samples = stress([
            (day(0).addingTimeInterval(3_600), 30),
            (day(0).addingTimeInterval(7_200), 85),
            (day(0).addingTimeInterval(10_800), 50),
        ])
        let peak = try #require(
            DashboardMetricComputer.stressPeak(samples: samples, calendar: calendar, today: today)
        )
        #expect(peak.value == 85)
        #expect(peak.timestamp == day(0).addingTimeInterval(7_200))
    }

    @Test
    func stressPeakIsNilWithoutSamplesOfTheDay() {
        #expect(DashboardMetricComputer.stressPeak(samples: [], calendar: calendar, today: today) == nil)
        let otherDay = stress([(day(-1).addingTimeInterval(3_600), 85)])
        #expect(
            DashboardMetricComputer.stressPeak(samples: otherDay, calendar: calendar, today: today) == nil
        )
    }

    // MARK: HRV balance zone

    @Test
    func hrvBalanceZoneClassifiesAgainstTheBaseline() {
        let baseline = (lower: 45.0, upper: 51.0)
        #expect(DashboardMetricComputer.hrvBalanceZone(lastNight: 40, baseline: baseline) == .below)
        #expect(DashboardMetricComputer.hrvBalanceZone(lastNight: 48, baseline: baseline) == .balanced)
        #expect(DashboardMetricComputer.hrvBalanceZone(lastNight: 60, baseline: baseline) == .above)
    }
}
