import Foundation

/// Result of the HealthInsights use case: the readiness score, the baseline
/// progress, the per-insight results that fired (training load is present
/// whenever computable), and the chart series the detail views render.
struct InsightsSnapshot: Equatable, Sendable {
    let readiness: ReadinessScore?
    /// Trailing calendar days (max 30) having both a sleep session and an
    /// activity total.
    let baselineDays: Int
    /// Days of data required for a complete baseline.
    let baselineTargetDays: Int
    let baselineComplete: Bool
    let deepSleepDebt: DeepSleepDebtResult?
    let sleepPerformance: SleepPerformanceResult?
    let remTrend: RemTrendResult?
    let sleepRegularity: SleepRegularityResult?
    /// Present whenever the ACWR is computable, regardless of band.
    let trainingLoad: TrainingLoadResult?
    let intensityDistribution: IntensityResult?
    let recoveryGap: RecoveryGapResult?
    let consistency: ConsistencyResult?
    let weeklyStructure: WeeklyStructureResult?
    /// Deep minutes of the 30 most recent nights.
    let deepSleepNights: [ChartPoint]
    /// REM share in percent of the 30 most recent nights.
    let remNights: [ChartPoint]
    /// Workload of the trailing 28 days that have activity data.
    let workloadDays: [ChartPoint]
    /// Moderate and vigorous minutes of the trailing 7 days that have data.
    let intensityDays: [DailyIntensity]
    /// Nocturnal HRV nightly medians of the trailing 30 nights.
    let nocturnalHrv: [ChartPoint]

    /// True when no insight data exists at all.
    var isEmpty: Bool {
        readiness == nil && deepSleepDebt == nil && sleepPerformance == nil
            && remTrend == nil && sleepRegularity == nil && trainingLoad == nil
            && intensityDistribution == nil && recoveryGap == nil && consistency == nil
            && weeklyStructure == nil && deepSleepNights.isEmpty && remNights.isEmpty
            && workloadDays.isEmpty && intensityDays.isEmpty && nocturnalHrv.isEmpty
    }
}
