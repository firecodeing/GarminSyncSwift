import Foundation

/// Result of the HealthInsights use case: the readiness score, the baseline
/// progress, the per-insight results that fired (training load is present
/// whenever computable), and the chart series the detail views render.
public struct InsightsSnapshot: Equatable, Sendable {
    public let readiness: ReadinessScore?
    /// Trailing calendar days (max 30) having both a sleep session and an
    /// activity total.
    public let baselineDays: Int
    /// Days of data required for a complete baseline.
    public let baselineTargetDays: Int
    public let baselineComplete: Bool
    public let deepSleepDebt: DeepSleepDebtResult?
    public let sleepPerformance: SleepPerformanceResult?
    public let remTrend: RemTrendResult?
    public let sleepRegularity: SleepRegularityResult?
    /// Present whenever the ACWR is computable, regardless of band.
    public let trainingLoad: TrainingLoadResult?
    public let intensityDistribution: IntensityResult?
    public let recoveryGap: RecoveryGapResult?
    public let consistency: ConsistencyResult?
    public let weeklyStructure: WeeklyStructureResult?
    /// Deep minutes of the 30 most recent nights.
    public let deepSleepNights: [ChartPoint]
    /// REM share in percent of the 30 most recent nights.
    public let remNights: [ChartPoint]
    /// Workload of the trailing 28 days that have activity data.
    public let workloadDays: [ChartPoint]
    /// Moderate and vigorous minutes of the trailing 7 days that have data.
    public let intensityDays: [DailyIntensity]
    /// Nocturnal HRV nightly medians of the trailing 30 nights.
    public let nocturnalHrv: [ChartPoint]

    /// Minimum trailing days carrying minute data the week-scale insight
    /// computers require to run.
    public static let minDaysWithMinutes = 4

    /// True when the trailing week carries enough minute data for the
    /// week-scale computers to have run. False means "no insight fired"
    /// reflects missing input, not balanced trends.
    public var activityMinutesSufficient: Bool {
        intensityDays.count >= Self.minDaysWithMinutes
    }

    /// True when no insight data exists at all.
    public var isEmpty: Bool {
        readiness == nil && deepSleepDebt == nil && sleepPerformance == nil
            && remTrend == nil && sleepRegularity == nil && trainingLoad == nil
            && intensityDistribution == nil && recoveryGap == nil && consistency == nil
            && weeklyStructure == nil && deepSleepNights.isEmpty && remNights.isEmpty
            && workloadDays.isEmpty && intensityDays.isEmpty && nocturnalHrv.isEmpty
    }
}
