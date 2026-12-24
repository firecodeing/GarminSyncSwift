import Domain
import Foundation

/// Maps the last-night HRV average against the persisted baseline range to
/// a status label. The dashboard card uses the short variant, the HRV detail
/// screen the detailed variant.
enum HrvStatusMapper {
    /// Short variant for the dashboard card: "low", "high", "balanced" or
    /// "no baseline".
    static func shortStatus(lastNight: Double, summary: MyDayStatsSnapshot.HrvSummary) -> String {
        guard let lower = summary.baselineBalancedLower, let upper = summary.baselineBalancedUpper else {
            return String(localized: "no baseline")
        }
        if lastNight < lower {
            return String(localized: "low")
        }
        if lastNight > upper {
            return String(localized: "high")
        }
        return String(localized: "balanced")
    }

    /// Detailed variant for the HRV detail screen, e.g. "low (below baseline)".
    static func detailedStatus(summary: MyDayStatsSnapshot.HrvSummary) -> String {
        guard let lastNight = summary.lastNightAverage else { return String(localized: "unknown") }
        guard let lower = summary.baselineBalancedLower, let upper = summary.baselineBalancedUpper else {
            return String(localized: "no baseline")
        }
        if lastNight < lower {
            return String(localized: "low (below baseline)")
        }
        if lastNight > upper {
            return String(localized: "high (above baseline)")
        }
        return String(localized: "balanced (within baseline)")
    }
}
