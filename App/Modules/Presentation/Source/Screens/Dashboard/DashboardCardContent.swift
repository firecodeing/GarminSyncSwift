import Domain
import Foundation

/// Pure display content of the dashboard screen (plan sections 5.1 and
/// 6), following the `InsightsCardContent` precedent: every header,
/// badge, value and takeaway is a pure function of the view model's
/// published state, so the view model keeps only the state and the
/// use-case wiring. Takeaways state only what the data supports; a
/// sentence that cannot be stated honestly is nil and the line stays
/// hidden — never a fabricated value.
struct DashboardCardContent {
    let myDayStats: MyDayStatsSnapshot
    /// The latest watch-reported HRV summary, loaded through the shared
    /// HrvNightSummary use case so the dashboard and the HRV detail screen
    /// show the same night average.
    let hrvNightSummary: MyDayStatsSnapshot.HrvSummary?
    let readiness: ReadinessScore?
    let dailyActivity: [DailyActivityTotal]
    let pipelineProgress: PipelineProgress
    let connectionState: GarminConnectionState
    let bluetoothState: BluetoothState

    init(
        myDayStats: MyDayStatsSnapshot,
        hrvNightSummary: MyDayStatsSnapshot.HrvSummary?,
        readiness: ReadinessScore?,
        dailyActivity: [DailyActivityTotal],
        pipelineProgress: PipelineProgress,
        connectionState: GarminConnectionState,
        bluetoothState: BluetoothState
    ) {
        self.myDayStats = myDayStats
        self.hrvNightSummary = hrvNightSummary
        self.readiness = readiness
        self.dailyActivity = dailyActivity
        self.pipelineProgress = pipelineProgress
        self.connectionState = connectionState
        self.bluetoothState = bluetoothState
    }

    // MARK: - Sync state

    var isSyncBusy: Bool {
        switch pipelineProgress.stage {
        case .idle, .completed, .failed:
            return false
        default:
            return true
        }
    }

    /// The Sync button requires a connected device and no active sync.
    var syncDisabled: Bool {
        connectionState != .connected || isSyncBusy
    }

    // MARK: - Header

    /// Today's activity total, or nil when today has no synced data —
    /// previous days are never shown as a fallback.
    var latestActivityTotal: DailyActivityTotal? {
        let calendar = Calendar.current
        return dailyActivity.last { total in
            calendar.isDate(total.date, inSameDayAs: Date())
                && (total.steps != nil || total.calories != nil || total.activeCalories != nil
                    || total.distance != nil || total.ascent != nil)
        }
    }

    /// Time-of-day greeting for the header.
    var greeting: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12:
            return String(localized: "Good morning")
        case 12..<17:
            return String(localized: "Good afternoon")
        default:
            return String(localized: "Good evening")
        }
    }

    /// Today's date as the header title.
    var todayTitle: String {
        DateFormatters.dayTitle(Date())
    }

    /// "Synced <date>" subtitle under the header title, or nil when no
    /// sync has been recorded yet.
    var syncSubtitle: String? {
        myDayStats.lastSyncDate.map { date in
            String(
                format: NSLocalizedString("Synced %@", comment: "Last-sync date subtitle"),
                DateFormatters.headerDate(date)
            )
        }
    }

    /// The connection warning shown while the watch is not connected:
    /// Bluetooth off (or unauthorized/unsupported) gets its own variant,
    /// every other state while disconnected is "watch not connected".
    /// Nil while connected, so no content renders.
    var connectionWarning: (systemImage: String, title: String, message: String)? {
        guard connectionState != .connected else { return nil }
        switch bluetoothState {
        case .poweredOff, .unauthorized, .unsupported:
            return (
                systemImage: "antenna.radiowaves.left.and.right",
                title: String(localized: "Bluetooth Is Off"),
                message: String(localized: "Turn on Bluetooth to reconnect your watch and sync new data.")
            )
        default:
            return (
                systemImage: "figure.run.circle",
                title: String(localized: "Watch Not Connected"),
                message: String(localized: "Open Settings to reconnect your watch or sync your data.")
            )
        }
    }

    /// Band label of the readiness pill, or nil while no readiness score
    /// is computable — the pill renders only alongside a score.
    var readinessBandLabel: String? {
        readiness.map { bandLabel(for: $0.band) }
    }

    /// Readiness band mapping: the pill label of each band.
    private func bandLabel(for band: ReadinessBand) -> String {
        switch band {
        case .ready:
            return String(localized: "Ready")
        case .moderate:
            return String(localized: "Moderate")
        case .recover:
            return String(localized: "Recover")
        }
    }

    /// The readiness banner's takeaway naming the strongest of the five
    /// weighted sub-scores (first in the fixed order wins ties), or nil
    /// while no score is computable — the banner then renders its
    /// collecting-baseline state (AC-R1c). Shared with the insights
    /// cards so a banner and its card never drift apart.
    var readinessTakeaway: String? {
        readiness.map { InsightsCardContent.readinessTakeaway(for: $0) }
    }

    // MARK: - Quick values

    /// Missing metric data renders as an em dash, never a fabricated value.
    var stepsValue: String {
        guard let steps = latestActivityTotal?.steps else { return "—" }
        return NumberFormatters.integer(steps)
    }

    var activeCaloriesValue: String {
        guard let activeCalories = latestActivityTotal?.activeCalories else { return "—" }
        return NumberFormatters.decimal1(activeCalories)
    }

    var bodyBatteryValue: String {
        guard let level = myDayStats.bodyBattery.currentLevel else { return "—" }
        return "\(level)"
    }

    var bodyBatterySymbol: String? {
        myDayStats.bodyBattery.currentLevel.map {
            BatterySymbolMapper.batterySymbol(for: $0)
        }
    }

    var sleepRowValue: String {
        guard let score = SleepScoreContent.score(
            session: myDayStats.sleep.session,
            assessment: myDayStats.sleep.assessment
        ) else { return "—" }
        return String(format: NSLocalizedString("Score %d", comment: "Sleep score"), score)
    }

    var stressRowValue: String {
        guard let score = myDayStats.stress.averageScore else { return "—" }
        return "\(score) · \(StressCategoryMapper.label(for: score))"
    }

    var hrvRowValue: String {
        guard
            let summary = hrvNightSummary,
            let lastNight = summary.lastNightAverage else { return "—" }
        return "\(Int(lastNight.rounded())) ms · \(HrvStatusMapper.shortStatus(lastNight: lastNight, summary: summary))"
    }

    // MARK: - Goal gauge

    /// Today's steps, or nil when today has no synced activity total.
    var todaysSteps: Int? {
        latestActivityTotal?.steps
    }

    /// Today's active energy in whole kilocalories, or nil.
    var todaysActiveEnergy: Int? {
        guard let activeCalories = latestActivityTotal?.activeCalories else { return nil }
        return Int(activeCalories.rounded())
    }

    /// The goal percent of a value against a goal: rounded and capped at
    /// 100; nil for a nil value or a zero/negative goal — never a
    /// fabricated percent (AC-R1b).
    static func goalPercent(value: Int?, goal: Int) -> Int? {
        guard let value, goal > 0 else { return nil }
        return min(Int((Double(value) / Double(goal) * 100).rounded()), 100)
    }

    /// Active energy vs the goal, as a capped percent.
    var activeEnergyGoalPercent: Int? {
        Self.goalPercent(value: todaysActiveEnergy, goal: activeEnergyGoal)
    }

    /// Steps vs the goal, as a capped percent.
    var stepsGoalPercent: Int? {
        Self.goalPercent(value: todaysSteps, goal: stepsGoal)
    }

    /// The synced daily step goal from the watch's goals file, or the A8
    /// design constant when the watch has not synced one.
    var stepsGoal: Int {
        myDayStats.goals?.stepsGoal ?? ActivityGoals.steps
    }

    /// The synced daily active-energy goal, or the A8 design constant.
    var activeEnergyGoal: Int {
        myDayStats.goals?.activeEnergyGoal ?? ActivityGoals.activeEnergyCalories
    }

    /// The goal gauge's energy legend, e.g. "612 of 700 kcal"; the value
    /// renders as an em dash when today has no active-energy total.
    var activeEnergyLegend: String {
        let value = todaysActiveEnergy.map { NumberFormatters.integer($0) } ?? "—"
        return String(
            format: NSLocalizedString(
                "%@ of %@ kcal",
                comment: "Goal gauge legend: active energy of the goal"
            ),
            value,
            NumberFormatters.integer(activeEnergyGoal)
        )
    }

    /// The goal gauge's steps legend, e.g. "8,432 of 10,000 steps".
    var stepsLegend: String {
        let value = todaysSteps.map { NumberFormatters.integer($0) } ?? "—"
        return String(
            format: NSLocalizedString(
                "%@ of %@ steps",
                comment: "Goal gauge legend: steps of the goal"
            ),
            value,
            NumberFormatters.integer(stepsGoal)
        )
    }

    // MARK: - Sleep card

    /// Last night's asleep duration (deep + light + REM, awake
    /// excluded), compact-formatted, or an em dash when there is no
    /// sleep data.
    var sleepValue: String {
        guard let session = myDayStats.sleep.session else { return "—" }
        let asleep = session.asleepDuration
        guard asleep > 0 else { return "—" }
        return DurationFormatters.compact(asleep)
    }

    /// The sleep card's value as parts with small unit spans (the HTML
    /// `7<span class="unit">h</span> 42<span class="unit">m</span>`
    /// grammar): the asleep hours and minutes; nil when there is no
    /// sleep data.
    var sleepValueParts: [MetricCardValuePart]? {
        guard let session = myDayStats.sleep.session else { return nil }
        let asleep = session.asleepDuration
        guard asleep > 0 else { return nil }
        return MetricCardValuePart.durationParts(asleep)
    }

    /// The sleep card's stage-strip segments for the axis-free mini
    /// chart slot (unknown stage strings skipped, ascending).
    var sleepStripSegments: [SleepStageStripView.Segment] {
        SleepStageStripView.segments(from: myDayStats.sleep.stageEvents)
    }

    /// The night's deep-sleep total derived from the same stage events
    /// the stage strip renders: the sum of deep-stage durations, unknown
    /// stage strings skipped; nil when no deep segment exists — never a
    /// fabricated value (AC-R1b).
    var deepSleepDuration: TimeInterval? {
        let deepDurations = myDayStats.sleep.stageEvents.compactMap { event -> TimeInterval? in
            guard SleepStageStripView.Stage(rawStage: event.stage) == .deep else { return nil }
            return max(0, event.endDate.timeIntervalSince(event.startDate))
        }
        guard !deepDurations.isEmpty else { return nil }
        return deepDurations.reduce(0, +)
    }

    /// The sleep card's deep-sleep secondary line, e.g. "Deep sleep
    /// 1h36m"; an em dash when the night has no deep segments.
    var deepSleepLine: String {
        let value = deepSleepDuration.map { DurationFormatters.compact($0) } ?? "—"
        return String(
            format: NSLocalizedString(
                "Deep sleep %@",
                comment: "Dashboard sleep card: deep-sleep secondary line"
            ),
            value
        )
    }

    /// The sleep card's status badge from the night's score (the
    /// session score, falling back to the assessment score): the score
    /// plus its band word, e.g. "84 good" (the HTML `#sleep-score-pill`
    /// text), tinted by the band. Nil without a score. Shared with the
    /// sleep detail hero through `SleepScoreContent`.
    var sleepBadge: StatusBadge? {
        guard let score = SleepScoreContent.score(
            session: myDayStats.sleep.session,
            assessment: myDayStats.sleep.assessment
        ) else {
            return nil
        }
        return SleepScoreContent.badge(score: score)
    }

    /// The sleep card's takeaway from the deep-sleep position within the
    /// night — whether deep sleep dominated the first or second half of
    /// the night span; nil when there is no deep data or the halves are
    /// equal (section 6).
    var sleepTakeaway: String? {
        let events = myDayStats.sleep.stageEvents.sorted { $0.startDate < $1.startDate }
        guard let first = events.first, let last = events.last, last.endDate > first.startDate else {
            return nil
        }
        let midpoint = first.startDate.addingTimeInterval(last.endDate.timeIntervalSince(first.startDate) / 2)
        var firstHalf = 0.0
        var secondHalf = 0.0
        for event in events where SleepStageStripView.Stage(rawStage: event.stage) == .deep {
            let duration = max(0, event.endDate.timeIntervalSince(event.startDate))
            if event.startDate < midpoint {
                firstHalf += duration
            } else {
                secondHalf += duration
            }
        }
        guard firstHalf + secondHalf > 0 else { return nil }
        if firstHalf > secondHalf {
            return String(localized: "Most of your deep sleep came in the first half of the night.")
        }
        if secondHalf > firstHalf {
            return String(localized: "Most of your deep sleep came in the second half of the night.")
        }
        return nil
    }

    // MARK: - Stress card

    /// Today's stress samples as chart points — today-only per Q14, the
    /// snapshot's stress series spans the 30-day navigation window.
    var todaysStressPoints: [ChartPoint] {
        let calendar = Calendar.current
        return myDayStats.stress.samples
            .filter { calendar.isDate($0.timestamp, inSameDayAs: Date()) }
            .map { ChartPoint(date: $0.timestamp, value: Double($0.value)) }
    }

    /// Today's average stress score, or an em dash.
    var stressValue: String {
        guard let score = myDayStats.stress.averageScore else { return "—" }
        return "\(score)"
    }

    /// The stress card's status badge from today's average via
    /// `StressCategoryMapper`: rest/low map to good (the HTML stress
    /// "Low" pill is `good`), medium warn, high red so the badge agrees
    /// with the category label.
    var stressBadge: StatusBadge? {
        guard let score = myDayStats.stress.averageScore else { return nil }
        let tint: StatusBadge.Tint
        switch score {
        case ...50:
            tint = .good
        case 51...75:
            tint = .warn
        default:
            tint = .accent(.heartRate)
        }
        return StatusBadge(text: StressCategoryMapper.label(for: score), tint: tint)
    }

    /// The stress card's takeaway naming the largest spike's time
    /// bucket, or nil when there are no samples today (section 6). The
    /// peak rule lives in the domain computer.
    var stressTakeaway: String? {
        guard let peak = DashboardMetricComputer.stressPeak(samples: myDayStats.stress.samples) else { return nil }
        return String(
            format: NSLocalizedString(
                "Stress peaked around %@.",
                comment: "Dashboard stress card takeaway: largest spike's time bucket"
            ),
            DateFormatters.timeOfDay(peak.timestamp)
        )
    }

    // MARK: - HRV card

    /// Last night's HRV average in whole milliseconds, or an em dash.
    var hrvValue: String {
        guard
            let summary = hrvNightSummary,
            let lastNight = summary.lastNightAverage else { return "—" }
        return "\(Int(lastNight.rounded()))"
    }

    /// The persisted HRV baseline for the balance gauge in the card's
    /// chart slot; nil when no baseline exists — the gauge is omitted
    /// rather than filled with a fabricated band.
    var hrvBaseline: (lower: Double, upper: Double)? {
        HrvBalanceGauge.baseline(from: hrvNightSummary)
    }

    /// Last night's HRV average for the gauge's marker; nil without data.
    var hrvLastNightAverage: Double? {
        hrvNightSummary?.lastNightAverage
    }

    /// The HRV card's status badge from `HrvStatusMapper`, tinted by the
    /// balance gauge's zone mapping (balanced info, low/high warn, no
    /// baseline info); nil without a last-night value. The zone
    /// classification lives in the domain.
    var hrvBadge: StatusBadge? {
        guard
            let summary = hrvNightSummary,
            let lastNight = summary.lastNightAverage else
        {
            return nil
        }
        let text = HrvStatusMapper.shortStatus(lastNight: lastNight, summary: summary)
        guard
            let lower = summary.baselineBalancedLower,
            let upper = summary.baselineBalancedUpper,
            upper > lower else
        {
            return StatusBadge(text: text, tint: .info)
        }
        let zone = DashboardMetricComputer.hrvBalanceZone(lastNight: lastNight, baseline: (lower, upper))
        // Balanced keeps the HTML "Steady" pill's info tint; the low and
        // high zones stay warn.
        return StatusBadge(text: text, tint: zone == .balanced ? .info : .warn)
    }

    /// The HRV card's takeaway against the persisted baseline, or nil
    /// when the baseline or the last-night value is missing — the line
    /// is hidden rather than filled with a generic sentence (section 6).
    var hrvTakeaway: String? {
        guard
            let summary = hrvNightSummary,
            let lastNight = summary.lastNightAverage,
            let lower = summary.baselineBalancedLower,
            let upper = summary.baselineBalancedUpper,
            upper > lower else
        {
            return nil
        }
        // The HTML takeaway ends with the same static pointer sentence
        // on every variant: "The 30-day trend lives on the HRV page."
        let trendPointer = String(
            localized: "The 30-day trend lives on the HRV page."
        )
        switch DashboardMetricComputer.hrvBalanceZone(lastNight: lastNight, baseline: (lower, upper)) {
        case .below:
            return String(
                localized: "Last night's average sits below your baseline — recovery may be lagging."
            ) + " " + trendPointer
        case .balanced:
            return String(
                localized: "Last night's average sits inside your baseline zone — recovery is on track."
            ) + " " + trendPointer
        case .above:
            return String(localized: "Last night's average sits above your baseline.") + " " + trendPointer
        }
    }

    // MARK: - Body Battery card

    /// Today's body-battery samples as chart points (today-only per
    /// Q14; the use case already loads since start of day, the filter
    /// keeps the rule explicit at the presentation boundary).
    var todaysBodyBatteryPoints: [ChartPoint] {
        let calendar = Calendar.current
        return myDayStats.bodyBattery.samples
            .filter { calendar.isDate($0.timestamp, inSameDayAs: Date()) }
            .map { ChartPoint(date: $0.timestamp, value: Double($0.level)) }
    }

    /// The body-battery card's drain/charge badge, derived from today's
    /// first vs last sample; nil with fewer than two samples or a flat
    /// day. The trend rule lives in the domain computer.
    var bodyBatteryBadge: StatusBadge? {
        guard let trend = DashboardMetricComputer.bodyBatteryTrend(samples: myDayStats.bodyBattery.samples) else {
            return nil
        }
        switch trend {
        case .charging:
            return StatusBadge(text: String(localized: "Charging"), tint: .good)
        case .draining:
            return StatusBadge(text: String(localized: "Draining"), tint: .warn)
        case .flat:
            return nil
        }
    }

    /// The body-battery card's takeaway comparing the overnight high
    /// with the current level, or nil when the day has fewer than two
    /// samples or is not draining (section 6). The drop rule lives in
    /// the domain computer.
    var bodyBatteryTakeaway: String? {
        guard let drop = DashboardMetricComputer.bodyBatteryOvernightDrop(samples: myDayStats.bodyBattery.samples) else { return nil }
        return String(
            format: NSLocalizedString(
                "Down from your overnight high of %d%% so far today.",
                comment: "Dashboard body battery takeaway: overnight high vs current"
            ),
            drop.high
        )
    }

    // MARK: - VO2 Max card

    /// The latest VO2 Max estimate in whole ml/kg/min, or an em dash.
    var vo2MaxValue: String {
        guard let entry = myDayStats.vo2Max else { return "—" }
        return "\(Int(entry.value.rounded()))"
    }

    /// The sport-category label of the latest estimate, or nil when the
    /// watch reported no category — the line stays hidden rather than
    /// guessing a sport.
    var vo2MaxCategoryLabel: String? {
        myDayStats.vo2Max?.category.map { categoryLabel(for: $0) }
    }

    /// The VO2 Max sport-category label.
    private func categoryLabel(for category: MyDayStatsSnapshot.Vo2MaxCategory) -> String {
        switch category {
        case .generic:
            return String(localized: "Generic")
        case .cycling:
            return String(localized: "Cycling")
        }
    }
}
