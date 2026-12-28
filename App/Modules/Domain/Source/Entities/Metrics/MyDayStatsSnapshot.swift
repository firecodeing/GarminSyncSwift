import Foundation

/// Immutable snapshot of everything the My Day dashboard and the new detail
/// screens need, built by the MyDayStats use case from the
/// MyDayStatsRepository. Missing data stays nil or empty — values are
/// never fabricated.
public struct MyDayStatsSnapshot: Equatable, Sendable {
    /// One persisted sleep stage event of a night (DAY hypnogram blocks).
    public struct SleepStageEvent: Equatable, Sendable {
        public let startDate: Date
        public let endDate: Date
        /// Raw stage value: "awake", "light", "rem" or "deep".
        public let stage: String

        public init(startDate: Date, endDate: Date, stage: String) {
            self.startDate = startDate
            self.endDate = endDate
            self.stage = stage
        }
    }

    /// A persisted sleep session with its stage durations. The duration
    /// fields are unchanged since the V3 schema so existing data keeps
    /// working for the WEEK/MONTH stacked bars.
    public struct SleepSession: Equatable, Sendable {
        public let startDate: Date
        public let endDate: Date?
        public let deepDuration: TimeInterval
        public let lightDuration: TimeInterval
        public let remDuration: TimeInterval
        public let awakeDuration: TimeInterval
        public let overallScore: Int?

        public init(
            startDate: Date,
            endDate: Date?,
            deepDuration: TimeInterval,
            lightDuration: TimeInterval,
            remDuration: TimeInterval,
            awakeDuration: TimeInterval,
            overallScore: Int?
        ) {
            self.startDate = startDate
            self.endDate = endDate
            self.deepDuration = deepDuration
            self.lightDuration = lightDuration
            self.remDuration = remDuration
            self.awakeDuration = awakeDuration
            self.overallScore = overallScore
        }

        /// The asleep duration (deep + light + REM, awake excluded).
        public var asleepDuration: TimeInterval {
            deepDuration + lightDuration + remDuration
        }

        /// The in-bed duration: end − start when the session has an
        /// end date, else the sum of all stage durations.
        public var inBedDuration: TimeInterval {
            if let endDate {
                return endDate.timeIntervalSince(startDate)
            }
            return deepDuration + lightDuration + remDuration + awakeDuration
        }
    }

    /// Per-stage scores of the latest sleep assessment, when present.
    public struct SleepAssessment: Equatable, Sendable {
        public let overallScore: Int?
        public let deepScore: Int?
        public let lightScore: Int?
        public let remScore: Int?
        public let awakeScore: Int?

        public init(
            overallScore: Int?,
            deepScore: Int?,
            lightScore: Int?,
            remScore: Int?,
            awakeScore: Int?
        ) {
            self.overallScore = overallScore
            self.deepScore = deepScore
            self.lightScore = lightScore
            self.remScore = remScore
            self.awakeScore = awakeScore
        }
    }

    /// Sleep stats: the last night plus the recent history for the
    /// WEEK, MONTH and 6M views.
    public struct SleepStats: Equatable, Sendable {
        public let session: SleepSession?
        public let assessment: SleepAssessment?
        /// Stage events of the last night, ascending by start date.
        public let stageEvents: [SleepStageEvent]
        /// Recent sessions ascending by start date, for the stacked bars.
        public let recentSessions: [SleepSession]
        /// S4 sleep regularity over the loaded sessions (plan section
        /// 4.2), nil when fewer nights than the computation requires
        /// are in the trailing 14-day window.
        public let sleepRegularity: SleepRegularityResult?

        public init(
            session: SleepSession? = nil,
            assessment: SleepAssessment? = nil,
            stageEvents: [SleepStageEvent] = [],
            recentSessions: [SleepSession] = [],
            sleepRegularity: SleepRegularityResult? = nil
        ) {
            self.session = session
            self.assessment = assessment
            self.stageEvents = stageEvents
            self.recentSessions = recentSessions
            self.sleepRegularity = sleepRegularity
        }
    }

    /// One body-battery sample.
    public struct BodyBatteryPoint: Equatable, Sendable {
        public let timestamp: Date
        public let level: Int

        public init(timestamp: Date, level: Int) {
            self.timestamp = timestamp
            self.level = level
        }
    }

    public struct BodyBatteryStats: Equatable, Sendable {
        /// Latest level since the start of the day, or nil when missing.
        public let currentLevel: Int?
        /// Samples since the start of the day, ascending by timestamp.
        public let samples: [BodyBatteryPoint]

        public init(currentLevel: Int? = nil, samples: [BodyBatteryPoint] = []) {
            self.currentLevel = currentLevel
            self.samples = samples
        }
    }

    /// One stress sample.
    public struct StressPoint: Equatable, Sendable {
        public let timestamp: Date
        public let value: Int

        public init(timestamp: Date, value: Int) {
            self.timestamp = timestamp
            self.value = value
        }
    }

    /// An activity record used as a timeline marker.
    public struct ActivityMarker: Equatable, Sendable {
        public let date: Date
        public let title: String

        public init(date: Date, title: String) {
            self.date = date
            self.title = title
        }
    }

    public struct StressStats: Equatable, Sendable {
        /// Today's average stress score, or nil when there are no samples.
        public let averageScore: Int?
        /// Stress samples over the date-navigation range, ascending.
        public let samples: [StressPoint]
        /// Activity records over the same range, ascending, for markers.
        public let markers: [ActivityMarker]

        public init(averageScore: Int? = nil, samples: [StressPoint] = [], markers: [ActivityMarker] = []) {
            self.averageScore = averageScore
            self.samples = samples
            self.markers = markers
        }
    }

    /// One HRV sample.
    public struct HrvPoint: Equatable, Sendable {
        public let timestamp: Date
        public let value: Double

        public init(timestamp: Date, value: Double) {
            self.timestamp = timestamp
            self.value = value
        }
    }

    /// Latest HRV summary entry: averages and baseline ranges.
    public struct HrvSummary: Equatable, Sendable {
        public let weeklyAverage: Double?
        public let lastNightAverage: Double?
        public let baselineLowUpper: Double?
        public let baselineBalancedLower: Double?
        public let baselineBalancedUpper: Double?

        public init(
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

    public struct HrvStats: Equatable, Sendable {
        public let summary: HrvSummary?
        /// Recent samples ascending by timestamp, for the trend line.
        public let samples: [HrvPoint]

        public init(summary: HrvSummary? = nil, samples: [HrvPoint] = []) {
            self.summary = summary
            self.samples = samples
        }
    }

    /// One watch-reported resting heart-rate entry (FIT
    /// `monitoring_hr_data`): the nightly resting value and the live
    /// current-day value, each individually optional.
    public struct RestingHeartRateEntry: Equatable, Sendable {
        /// The entry's timestamp; it maps to the calendar day of the
        /// watch report.
        public let date: Date
        /// The watch's nightly resting heart rate, or nil.
        public let restingHeartRate: Int?
        /// The watch's live current-day resting value, or nil.
        public let currentDayRestingHeartRate: Int?

        public init(
            date: Date,
            restingHeartRate: Int? = nil,
            currentDayRestingHeartRate: Int? = nil
        ) {
            self.date = date
            self.restingHeartRate = restingHeartRate
            self.currentDayRestingHeartRate = currentDayRestingHeartRate
        }
    }

    /// The user's daily goals synced by the watch in its GOALS file:
    /// the targets configured in Garmin Connect, or nil fields when the
    /// watch has not synced a goal of that kind.
    public struct Goals: Equatable, Sendable {
        public let stepsGoal: Int?
        public let activeEnergyGoal: Int?

        public init(stepsGoal: Int? = nil, activeEnergyGoal: Int? = nil) {
            self.stepsGoal = stepsGoal
            self.activeEnergyGoal = activeEnergyGoal
        }
    }

    /// The sport category of a VO2 Max estimate, mirroring the watch's
    /// `max_met_data` category.
    public enum Vo2MaxCategory: Equatable, Sendable {
        case generic
        case cycling
    }

    /// One watch-reported VO2 Max estimate (FIT `max_met_data`).
    public struct Vo2MaxEntry: Equatable, Sendable {
        /// Milliliters of oxygen per kilogram per minute.
        public let value: Double
        /// The sport category the estimate belongs to, or nil when the
        /// watch reported no category.
        public let category: Vo2MaxCategory?

        public init(value: Double, category: Vo2MaxCategory? = nil) {
            self.value = value
            self.category = category
        }
    }

    /// Last sync date for the Summary header subtitle (D9), or nil.
    public let lastSyncDate: Date?
    public let sleep: SleepStats
    public let bodyBattery: BodyBatteryStats
    public let stress: StressStats
    public let hrv: HrvStats
    /// The latest VO2 Max estimate, or nil when none is persisted.
    public let vo2Max: Vo2MaxEntry?
    /// The user's synced daily goals, or nil when none are persisted.
    public let goals: Goals?

    public init(
        lastSyncDate: Date? = nil,
        sleep: SleepStats = SleepStats(),
        bodyBattery: BodyBatteryStats = BodyBatteryStats(),
        stress: StressStats = StressStats(),
        hrv: HrvStats = HrvStats(),
        vo2Max: Vo2MaxEntry? = nil,
        goals: Goals? = nil
    ) {
        self.lastSyncDate = lastSyncDate
        self.sleep = sleep
        self.bodyBattery = bodyBattery
        self.stress = stress
        self.hrv = hrv
        self.vo2Max = vo2Max
        self.goals = goals
    }
}
