import Foundation
import Testing
@testable import Domain
@testable import Presentation

struct HrvStatusMapperTests {
    @Test
    func shortStatusReportsNoBaselineWithoutBaselineRange() {
        let summary = MyDayStatsSnapshot.HrvSummary(lastNightAverage: 42)

        #expect(HrvStatusMapper.shortStatus(lastNight: 42, summary: summary) == String(localized: "no baseline"))
    }

    @Test
    func shortStatusReportsLowHighAndBalancedAgainstBaseline() {
        let summary = MyDayStatsSnapshot.HrvSummary(
            lastNightAverage: 42,
            baselineBalancedLower: 40,
            baselineBalancedUpper: 60
        )

        #expect(HrvStatusMapper.shortStatus(lastNight: 30, summary: summary) == String(localized: "low"))
        #expect(HrvStatusMapper.shortStatus(lastNight: 70, summary: summary) == String(localized: "high"))
        #expect(HrvStatusMapper.shortStatus(lastNight: 50, summary: summary) == String(localized: "balanced"))
    }

    @Test
    func detailedStatusReportsUnknownWithoutLastNight() {
        let summary = MyDayStatsSnapshot.HrvSummary(
            baselineBalancedLower: 40,
            baselineBalancedUpper: 60
        )

        #expect(HrvStatusMapper.detailedStatus(summary: summary) == String(localized: "unknown"))
    }

    @Test
    func detailedStatusReportsNoBaselineWithoutBaselineRange() {
        let summary = MyDayStatsSnapshot.HrvSummary(lastNightAverage: 42)

        #expect(HrvStatusMapper.detailedStatus(summary: summary) == String(localized: "no baseline"))
    }

    @Test
    func detailedStatusReportsVariantsAgainstBaseline() {
        let summary = MyDayStatsSnapshot.HrvSummary(
            lastNightAverage: 42,
            baselineBalancedLower: 40,
            baselineBalancedUpper: 60
        )

        #expect(
            HrvStatusMapper.detailedStatus(summary: summary.withLastNight(30))
                == String(localized: "low (below baseline)")
        )
        #expect(
            HrvStatusMapper.detailedStatus(summary: summary.withLastNight(70))
                == String(localized: "high (above baseline)")
        )
        #expect(
            HrvStatusMapper.detailedStatus(summary: summary)
                == String(localized: "balanced (within baseline)")
        )
    }
}

extension MyDayStatsSnapshot.HrvSummary {
    fileprivate func withLastNight(_ value: Double) -> MyDayStatsSnapshot.HrvSummary {
        MyDayStatsSnapshot.HrvSummary(
            weeklyAverage: weeklyAverage,
            lastNightAverage: value,
            baselineLowUpper: baselineLowUpper,
            baselineBalancedLower: baselineBalancedLower,
            baselineBalancedUpper: baselineBalancedUpper
        )
    }
}
