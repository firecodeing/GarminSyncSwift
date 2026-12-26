import Foundation

/// Pure statistical helper functions shared by the insight computers.
/// All functions are static; the type is never instantiated.
public enum InsightStatistics {
    /// Minimum data points required for a 30-day baseline median.
    public static let minBaselinePoints = 7

    public static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[middle - 1] + sorted[middle]) / 2
        }
        return sorted[middle]
    }

    public static func mean(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    /// Population standard deviation.
    public static func standardDeviation(_ values: [Double]) -> Double? {
        guard let mean = mean(values) else { return nil }
        let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)
        return sqrt(variance)
    }

    /// Coefficient of variation (population std dev / mean), nil when the
    /// mean is not positive.
    public static func coefficientOfVariation(_ values: [Double]) -> Double? {
        guard
            let mean = mean(values), mean > 0,
            let stdDev = standardDeviation(values) else { return nil }
        return stdDev / mean
    }

    /// Pearson correlation coefficient, or nil when either series has no
    /// variance.
    public static func pearson(_ xs: [Double], _ ys: [Double]) -> Double? {
        guard xs.count == ys.count, xs.count >= 2 else { return nil }
        guard let meanX = mean(xs), let meanY = mean(ys) else { return nil }
        var numerator = 0.0
        var sumXSquared = 0.0
        var sumYSquared = 0.0
        for (x, y) in zip(xs, ys) {
            numerator += (x - meanX) * (y - meanY)
            sumXSquared += (x - meanX) * (x - meanX)
            sumYSquared += (y - meanY) * (y - meanY)
        }
        guard sumXSquared > 0, sumYSquared > 0 else { return nil }
        return numerator / sqrt(sumXSquared * sumYSquared)
    }

    public static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        min(max(value, low), high)
    }

    /// Maps a nightly-vs-baseline ratio to a 0–100 sub-score around 50:
    /// a ±50% deviation maps to 0/100, clamped.
    public static func ratioSubScore(_ ratio: Double) -> Double {
        clamp(50 + 200 * (ratio - 1), 0, 100)
    }

    /// Median of the values available on the given days, requiring at least
    /// `minPoints` days with data.
    public static func baselineMedian(
        _ days: [Date],
        minPoints: Int = minBaselinePoints,
        values: (Date) -> Double?
    ) -> Double? {
        let collected = days.compactMap(values)
        guard collected.count >= minPoints else { return nil }
        return median(collected)
    }
}
