import Foundation

/// Immutable snapshot of everything the My Day dashboard and the new detail
/// screens need, built by the MyDayStats use case from the
/// MyDayStatsRepository. Missing data stays nil or empty — values are
/// never fabricated.
struct MyDayStatsSnapshot: Equatable, Sendable {
    /// One persisted sleep stage event of a night (DAY hypnogram blocks).
    struct SleepStageEvent: Equatable, Sendable {
        let startDate: Date
        let endDate: Date
        /// Raw stage value: "awake", "light", "rem" or "deep".
        let stage: String
    }

    /// A persisted sleep session with its stage durations. The duration
    /// fields are unchanged since the V3 schema so existing data keeps
    /// working for the WEEK/MONTH stacked bars.
    struct SleepSession: Equatable, Sendable {
        let startDate: Date
        let endDate: Date?
        let deepDuration: TimeInterval
        let lightDuration: TimeInterval
        let remDuration: TimeInterval
        let awakeDuration: TimeInterval
        let overallScore: Int?
    }

    /// Per-stage scores of the latest sleep assessment, when present.
    struct SleepAssessment: Equatable, Sendable {
        let overallScore: Int?
        let deepScore: Int?
        let lightScore: Int?
        let remScore: Int?
        let awakeScore: Int?
    }

    /// Sleep stats: the last night plus the recent history for the
    /// WEEK, MONTH and 6M views.
    struct SleepStats: Equatable, Sendable {
        let session: SleepSession?
        let assessment: SleepAssessment?
        /// Stage events of the last night, ascending by start date.
        let stageEvents: [SleepStageEvent]
        /// Recent sessions ascending by start date, for the stacked bars.
        let recentSessions: [SleepSession]

        init(
            session: SleepSession? = nil,
            assessment: SleepAssessment? = nil,
            stageEvents: [SleepStageEvent] = [],
            recentSessions: [SleepSession] = []
        ) {
            self.session = session
            self.assessment = assessment
            self.stageEvents = stageEvents
            self.recentSessions = recentSessions
        }
    }

    /// One body-battery sample.
    struct BodyBatteryPoint: Equatable, Sendable {
        let timestamp: Date
        let level: Int
    }

    struct BodyBatteryStats: Equatable, Sendable {
        /// Latest level since the start of the day, or nil when missing.
        let currentLevel: Int?
        /// Samples since the start of the day, ascending by timestamp.
        let samples: [BodyBatteryPoint]

        init(currentLevel: Int? = nil, samples: [BodyBatteryPoint] = []) {
            self.currentLevel = currentLevel
            self.samples = samples
        }
    }

    /// One stress sample.
    struct StressPoint: Equatable, Sendable {
        let timestamp: Date
        let value: Int
    }

    /// An activity record used as a timeline marker.
    struct ActivityMarker: Equatable, Sendable {
        let date: Date
        let title: String
    }

    struct StressStats: Equatable, Sendable {
        /// Today's average stress score, or nil when there are no samples.
        let averageScore: Int?
        /// Stress samples over the date-navigation range, ascending.
        let samples: [StressPoint]
        /// Activity records over the same range, ascending, for markers.
        let markers: [ActivityMarker]

        init(averageScore: Int? = nil, samples: [StressPoint] = [], markers: [ActivityMarker] = []) {
            self.averageScore = averageScore
            self.samples = samples
            self.markers = markers
        }
    }

    /// One HRV sample.
    struct HrvPoint: Equatable, Sendable {
        let timestamp: Date
        let value: Double
    }

    /// Latest HRV summary entry: averages and baseline ranges.
    struct HrvSummary: Equatable, Sendable {
        let weeklyAverage: Double?
        let lastNightAverage: Double?
        let baselineLowUpper: Double?
        let baselineBalancedLower: Double?
        let baselineBalancedUpper: Double?

        init(
            weeklyAverage: Double? = nil,
            lastNightAverage: Double? = nil,
            baselineLowUpper: Double? = nil,
            baselineBalancedLower: Double? = nil,
            baselineBalancedUpper: Double? = nil
        ) {
            self.weeklyAverage = weeklyAverage
            self.lastNightAverage = lastNightAverage
            self.baselineLowUpper = baselineLowUpper
            self.baselineBalancedLower = baselineBalancedLower
            self.baselineBalancedUpper = baselineBalancedUpper
        }
    }

    struct HrvStats: Equatable, Sendable {
        let summary: HrvSummary?
        /// Recent samples ascending by timestamp, for the trend line.
        let samples: [HrvPoint]

        init(summary: HrvSummary? = nil, samples: [HrvPoint] = []) {
            self.summary = summary
            self.samples = samples
        }
    }

    /// Last sync date for the Summary header subtitle (D9), or nil.
    let lastSyncDate: Date?
    let sleep: SleepStats
    let bodyBattery: BodyBatteryStats
    let stress: StressStats
    let hrv: HrvStats

    init(
        lastSyncDate: Date? = nil,
        sleep: SleepStats = SleepStats(),
        bodyBattery: BodyBatteryStats = BodyBatteryStats(),
        stress: StressStats = StressStats(),
        hrv: HrvStats = HrvStats()
    ) {
        self.lastSyncDate = lastSyncDate
        self.sleep = sleep
        self.bodyBattery = bodyBattery
        self.stress = stress
        self.hrv = hrv
    }
}
