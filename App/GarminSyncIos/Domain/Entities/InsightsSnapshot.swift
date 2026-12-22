import Foundation

/// Band of the Training Readiness Score.
enum ReadinessBand: Equatable {
    case ready
    case moderate
    case recover
}

/// ACWR band of the training-load insight.
enum AcwrBand: Equatable {
    /// ACWR above 1.5 — workload spiking above the chronic baseline.
    case high
    /// ACWR below 0.7 — workload dropping far below the chronic baseline.
    case low
    /// ACWR within 0.8–1.3.
    case sustainable
    /// Any other ACWR.
    case intermediate
}

/// Suggestion of the weekly-structure insight; the card fires when the
/// suggestion list is non-empty.
enum WeeklySuggestion: Equatable {
    case noRestDay
    case tooManyTrainingDays
    case longestDayDominant
    case clusteredRestDays
}

/// One daily value of a chart series.
struct DailyValue: Equatable {
    let day: Date
    let value: Double
}

/// Moderate and vigorous minutes of one day.
struct DailyIntensity: Equatable {
    let day: Date
    let moderateMinutes: Double
    let vigorousMinutes: Double
}

/// One nocturnal HRV value of a chart series.
struct HrvValue: Equatable {
    let timestamp: Date
    let value: Double
}

/// Deep Sleep Debt (S1): the 7-night average deep minutes against the
/// 30-night baseline median.
struct DeepSleepDebtResult: Equatable {
    let averageDeepMinutes: Double
    let baselineDeepMinutes: Double
    /// Baseline minus average; positive means a deficit.
    let deficitMinutes: Double
}

/// Sleep→Performance Correlation (S2): Pearson correlation between nightly
/// sleep quality and next-day workload.
struct SleepPerformanceResult: Equatable {
    let pearson: Double
    let pairCount: Int
}

/// REM Trend (S3): last night's REM share against the 30-night baseline.
struct RemTrendResult: Equatable {
    /// Last night's REM share in percent.
    let lastRemPercent: Double
    /// 30-night baseline median REM share in percent.
    let baselineRemPercent: Double
    /// Baseline minus last night, in percentage points.
    let dropPoints: Double
}

/// Sleep Regularity (S4): spread of sleep start times over the trailing
/// 14 nights.
struct SleepRegularityResult: Equatable {
    /// Population standard deviation of start times, in minutes since midnight.
    let startTimeStdDevMinutes: Double
    let nightCount: Int
}

/// Training Load (A1): acute-to-chronic workload ratio. Present whenever
/// computable; the band carries whether it fires.
struct TrainingLoadResult: Equatable {
    let acwr: Double
    let acuteLoad: Double
    let chronicLoad: Double
    let band: AcwrBand
}

/// Intensity Distribution (A2): vigorous share of weekly minutes.
struct IntensityResult: Equatable {
    /// Vigorous share of total minutes in percent.
    let vigorousPercent: Double
    let totalModerateMinutes: Double
    let totalVigorousMinutes: Double
}

/// Recovery Gap (A3): suppressed nocturnal-HRV nights after hard training.
struct RecoveryGapResult: Equatable {
    /// Suppressed nights within the trailing 7 days.
    let suppressedNights: Int
    /// 30-night baseline median nocturnal HRV.
    let baselineHrv: Double
}

/// Consistency vs Intensity (A4): coefficients of variation over the
/// trailing 14 days.
struct ConsistencyResult: Equatable {
    let stepsCV: Double
    let vigorousCV: Double
}

/// Weekly Structure (A5): placement of training and rest days.
struct WeeklyStructureResult: Equatable {
    let trainingDays: Int
    let restDays: Int
    let longestDayWorkload: Double
    let medianDayWorkload: Double
    let suggestions: [WeeklySuggestion]
}

/// Training Readiness Score (R1): weighted 0–100 composite with its band
/// and the five component sub-scores.
struct ReadinessScore: Equatable {
    /// Composite score, 0–100.
    let score: Int
    let hrvSubScore: Int
    let rhrSubScore: Int
    let sleepSubScore: Int
    let loadSubScore: Int
    let recoverySubScore: Int

    /// Band: 80–100 Ready, 60–79 Moderate, 0–59 Recover.
    var band: ReadinessBand {
        if score >= 80 { return .ready }
        if score >= 60 { return .moderate }
        return .recover
    }
}

/// Result of the HealthInsights use case: the readiness score, the baseline
/// progress, the per-insight results that fired (training load is present
/// whenever computable), and the chart series the detail views render.
struct InsightsSnapshot: Equatable {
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
    let deepSleepNights: [DailyValue]
    /// REM share in percent of the 30 most recent nights.
    let remNights: [DailyValue]
    /// Workload of the trailing 28 days that have activity data.
    let workloadDays: [DailyValue]
    /// Moderate and vigorous minutes of the trailing 7 days that have data.
    let intensityDays: [DailyIntensity]
    /// Nocturnal HRV nightly medians of the trailing 30 nights.
    let nocturnalHrv: [HrvValue]

    /// True when no insight data exists at all.
    var isEmpty: Bool {
        readiness == nil && deepSleepDebt == nil && sleepPerformance == nil
            && remTrend == nil && sleepRegularity == nil && trainingLoad == nil
            && intensityDistribution == nil && recoveryGap == nil && consistency == nil
            && weeklyStructure == nil && deepSleepNights.isEmpty && remNights.isEmpty
            && workloadDays.isEmpty && intensityDays.isEmpty && nocturnalHrv.isEmpty
    }
}
