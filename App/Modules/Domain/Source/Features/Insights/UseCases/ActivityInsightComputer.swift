import Foundation

/// Computes the activity insights (A1–A5) and the activity chart series
/// over `InsightData`. Pure computation — no fetching, no side effects.
public struct ActivityInsightComputer {
    public let data: InsightData

    /// A1 Training Load (ACWR): mean workload of the trailing 7 days over
    /// the mean workload of the trailing 28 days including the acute week.
    /// Both means divide by the full window length — days without minute
    /// data count as zero workload — so the values reconcile exactly with
    /// the `workloadDays` chart (window sum ÷ window length, no
    /// mean-over-available-days drift). Present whenever computable; the
    /// band carries whether it fires. Coverage counts the days carrying
    /// minute data (rest days with recorded zero minutes included), not the
    /// days with positive workload, so a weekly pattern with two rest days
    /// per week stays computable.
    public func trainingLoad() -> TrainingLoadResult? {
        let acuteWorkloads = data.trailingDays(7).map { day -> Double in
            guard let total = data.activityByDay[day] else { return 0 }
            return data.workload(of: total) ?? 0
        }
        let chronicWorkloads = data.trailingDays(28).map { day -> Double in
            guard let total = data.activityByDay[day] else { return 0 }
            return data.workload(of: total) ?? 0
        }
        let acuteDaysWithData = data.trailingDays(7).filter { day in
            guard let total = data.activityByDay[day] else { return false }
            return data.workload(of: total) != nil
        }.count
        let chronicDaysWithData = data.trailingDays(28).filter { day in
            guard let total = data.activityByDay[day] else { return false }
            return data.workload(of: total) != nil
        }.count
        guard acuteDaysWithData >= 5, chronicDaysWithData >= 21 else { return nil }
        guard
            let acute = InsightStatistics.mean(acuteWorkloads),
            let chronic = InsightStatistics.mean(chronicWorkloads),
            chronic > 0 else { return nil }
        let acwr = acute / chronic
        let band: AcwrBand
        if acwr > 1.5 {
            band = .high
        } else if acwr < 0.7 {
            band = .low
        } else if (0.8...1.3).contains(acwr) {
            band = .sustainable
        } else {
            band = .intermediate
        }
        return TrainingLoadResult(acwr: acwr, acuteLoad: acute, chronicLoad: chronic, band: band)
    }

    /// A2 Intensity Distribution: vigorous share of weekly minutes below 15%
    /// or above 40%.
    public func intensityDistribution() -> IntensityResult? {
        let daysWithMinutes = data.trailingDays(7).compactMap { data.activityByDay[$0] }.filter {
            $0.moderateMinutes != nil || $0.vigorousMinutes != nil
        }
        guard daysWithMinutes.count >= 4 else { return nil }
        let totalModerate = daysWithMinutes.reduce(0) { $0 + Double($1.moderateMinutes ?? 0) }
        let totalVigorous = daysWithMinutes.reduce(0) { $0 + Double($1.vigorousMinutes ?? 0) }
        let total = totalModerate + totalVigorous
        guard total > 0 else { return nil }
        let percent = totalVigorous / total * 100
        guard percent < 15 || percent > 40 else { return nil }
        return IntensityResult(
            vigorousPercent: percent,
            totalModerateMinutes: totalModerate,
            totalVigorousMinutes: totalVigorous
        )
    }

    /// A3 Recovery Gap: at least 3 suppressed nights within the trailing
    /// 7 days.
    public func recoveryGap() -> RecoveryGapResult? {
        guard
            let baseline = InsightStatistics.baselineMedian(
                data.baselineWindow, values: { data.nightlyHrv[$0] }
            ) else { return nil }
        let suppressed = data.suppressedNights(baselineHrv: baseline)
        guard suppressed.count >= 3 else { return nil }
        return RecoveryGapResult(suppressedNights: suppressed.count, baselineHrv: baseline)
    }

    /// A4 Consistency vs Intensity: over the trailing 14 days, steps CV
    /// below 0.20 and vigorous-minutes CV above 0.60.
    public func consistency() -> ConsistencyResult? {
        let paired = data.trailingDays(14).compactMap { data.activityByDay[$0] }.filter {
            $0.steps != nil && $0.vigorousMinutes != nil
        }
        guard paired.count >= 10 else { return nil }
        let steps = paired.map { Double($0.steps ?? 0) }
        let vigorous = paired.map { Double($0.vigorousMinutes ?? 0) }
        guard
            let stepsCV = InsightStatistics.coefficientOfVariation(steps),
            let vigorousCV = InsightStatistics.coefficientOfVariation(vigorous) else { return nil }
        guard stepsCV < 0.20 && vigorousCV > 0.60 else { return nil }
        return ConsistencyResult(stepsCV: stepsCV, vigorousCV: vigorousCV)
    }

    /// A5 Weekly Structure: rest-day placement over the trailing 7 calendar
    /// days; fires with suggestions when the week is unbalanced.
    public func weeklyStructure() -> WeeklyStructureResult? {
        let days = data.trailingDays(7)
        let workloads = days.compactMap { day -> (Date, Double)? in
            guard
                let total = data.activityByDay[day],
                let dayWorkload = data.workload(of: total) else { return nil }
            return (day, dayWorkload)
        }
        guard workloads.count >= 4 else { return nil }
        let trainingDays = workloads.filter { $0.1 > 0 }
        let restDays = workloads.filter { $0.1 == 0 }
        let allWorkloads = workloads.map(\.1)
        guard let medianWorkload = InsightStatistics.median(allWorkloads) else { return nil }
        let longest = allWorkloads.max() ?? 0
        var suggestions: [WeeklySuggestion] = []
        if restDays.isEmpty {
            suggestions.append(.noRestDay)
        }
        if trainingDays.count >= 6 {
            suggestions.append(.tooManyTrainingDays)
        }
        if longest > 2 * medianWorkload {
            suggestions.append(.longestDayDominant)
        }
        if !restDays.isEmpty {
            let restIndices = restDays.compactMap { days.firstIndex(of: $0.0) }
            let allInFirstTwo = restIndices.allSatisfy { $0 <= 1 }
            let allInLastTwo = restIndices.allSatisfy { $0 >= 5 }
            if allInFirstTwo || allInLastTwo {
                suggestions.append(.clusteredRestDays)
            }
        }
        guard !suggestions.isEmpty else { return nil }
        return WeeklyStructureResult(
            trainingDays: trainingDays.count,
            restDays: restDays.count,
            longestDayWorkload: longest,
            medianDayWorkload: medianWorkload,
            suggestions: suggestions
        )
    }

    // MARK: - Chart series

    /// Workload of the trailing 28 days, zero-filled for days without
    /// activity data: the bars cover the exact window the acute/chronic
    /// means below the chart average over, so a rest day reads as a zero
    /// bar instead of vanishing while the means still count it. Empty
    /// when no day of the window has data.
    public var workloadDays: [ChartPoint] {
        let days = data.trailingDays(28)
        var workloadByDay: [Date: Double] = [:]
        for day in days {
            if let total = data.activityByDay[day], let dayWorkload = data.workload(of: total) {
                workloadByDay[day] = dayWorkload
            }
        }
        guard !workloadByDay.isEmpty else { return [] }
        return days.map { ChartPoint(date: $0, value: workloadByDay[$0] ?? 0) }
    }

    /// Moderate and vigorous minutes of the trailing 7 days that have data.
    public var intensityDays: [DailyIntensity] {
        data.trailingDays(7).compactMap { day in
            guard
                let total = data.activityByDay[day],
                total.moderateMinutes != nil || total.vigorousMinutes != nil else { return nil }
            return DailyIntensity(
                day: day,
                moderateMinutes: Double(total.moderateMinutes ?? 0),
                vigorousMinutes: Double(total.vigorousMinutes ?? 0)
            )
        }
    }

    /// Nocturnal HRV nightly medians of the trailing 30 nights,
    /// timestamped at the night's actual time-to-bed (the session start,
    /// falling back to 22:00 of the night's day when the session start
    /// is unknown).
    public var nocturnalHrv: [ChartPoint] {
        data.trailingDays(30).compactMap { day in
            guard let value = data.nightlyHrv[day] else { return nil }
            let timestamp = data.nights[day]?.startDate
                ?? data.calendar.date(byAdding: .hour, value: 22, to: day)
                ?? day
            return ChartPoint(date: timestamp, value: value)
        }
    }
}
