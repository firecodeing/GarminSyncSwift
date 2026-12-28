import Domain
import Foundation

#if DEBUG
import Persistence
import SQLiteData

extension SyncPersistenceService: DebugDataStore {
    /// UUID string of the registered device, or nil when no device is
    /// registered. The debug menu uses it to disable seeding. The read
    /// constructs a fresh store, whose sync accessor lazy-loads the
    /// registration row from the database on first access.
    public var registeredDeviceId: String? {
        get async {
            await MainActor.run { DeviceRegistrationStore().lastConnectedDeviceId?.uuidString }
        }
    }

    /// Seeds example data for the registered device. Returns false when no
    /// device is registered, in which case nothing is inserted.
    public func insertExampleDataForRegisteredDevice(now: Date = Date()) async -> Bool {
        guard let deviceId = await registeredDeviceId else { return false }
        await insertExampleData(deviceId: deviceId, deviceName: "Example Watch", now: now)
        return true
    }

    /// Inserts example data for the given device covering the full insight
    /// fetch window: daily activity samples with cumulative daily counters,
    /// body battery, stress and HRV summary entries for every day, one sleep
    /// session with a hypnogram of stage events and a morning assessment per
    /// night, nightly HRV samples, overnight heart-rate rows, and the
    /// watch-reported entries (HRV summaries with a suppressed-aware
    /// last-night average and one morning-dated resting heart-rate entry
    /// per night) that drive the insights pipeline.
    public func insertExampleData(deviceId: String, deviceName: String, now: Date) async {
        let calendar = Calendar.current
        try? write { db in
            let device = try Self.findOrCreateExampleDevice(
                in: db, deviceId: deviceId, deviceName: deviceName, now: now
            )
            var random = DebugRandom(seed: 0x5EED)
            try seedActivitySamples(calendar: calendar, in: db, device: device, now: now, random: &random)
            try seedSleep(calendar: calendar, in: db, device: device, now: now, random: &random)
            try seedOvernightHeartRates(calendar: calendar, in: db, device: device, now: now, random: &random)
            try seedBodyBattery(calendar: calendar, in: db, device: device, now: now, random: &random)
            try seedStress(calendar: calendar, in: db, device: device, now: now, random: &random)
            try seedHrv(calendar: calendar, in: db, device: device, now: now, random: &random)
            try seedRestingHeartRates(calendar: calendar, in: db, device: device, now: now, random: &random)
        }
    }

    /// Deletes every row of every registered model, then saves. Also clears
    /// the device registration row through the registration store.
    /// Destructive: only reachable from the debug menu behind a confirmation
    /// dialog.
    public func clearAllData() async throws {
        try write { db in
            try deleteAllRows(ActivitySample.self, in: db)
            try deleteAllRows(Workout.self, in: db)
            try deleteAllRows(WorkoutLap.self, in: db)
            try deleteAllRows(ActivityRecord.self, in: db)
            try deleteAllRows(WorkoutTimeInZone.self, in: db)
            try deleteAllRows(HrZoneConfigEntry.self, in: db)
            try deleteAllRows(SleepSession.self, in: db)
            try deleteAllRows(SleepStageEvent.self, in: db)
            try deleteAllRows(EstimatedSleepStageSpan.self, in: db)
            try deleteAllRows(EstimatedSleepSession.self, in: db)
            try deleteAllRows(SleepRestlessMomentsSample.self, in: db)
            try deleteAllRows(RawSleepMinute.self, in: db)
            try deleteAllRows(PaiScore.self, in: db)
            try deleteAllRows(StressSample.self, in: db)
            try deleteAllRows(BodyBatterySample.self, in: db)
            try deleteAllRows(DeviceBatterySampleEntry.self, in: db)
            try deleteAllRows(Spo2Sample.self, in: db)
            try deleteAllRows(RespirationRateSample.self, in: db)
            try deleteAllRows(HrvSample.self, in: db)
            try deleteAllRows(RestingHeartRateEntry.self, in: db)
            try deleteAllRows(RestingMetabolicRateEntry.self, in: db)
            try deleteAllRows(SleepAssessmentEntry.self, in: db)
            try deleteAllRows(SleepDisruptionEntry.self, in: db)
            try deleteAllRows(HrvSummaryEntry.self, in: db)
            try deleteAllRows(WeightEntry.self, in: db)
            try deleteAllRows(BloodPressureEntry.self, in: db)
            try deleteAllRows(GoalEntry.self, in: db)
            try deleteAllRows(UserProfileEntry.self, in: db)
            try deleteAllRows(Vo2MaxSample.self, in: db)
            try deleteAllRows(HillScoreSample.self, in: db)
            try deleteAllRows(TrainingReadinessSample.self, in: db)
            try deleteAllRows(RecoveryTimeSample.self, in: db)
            try deleteAllRows(EnduranceScoreSample.self, in: db)
            try deleteAllRows(FunctionalMetricsSample.self, in: db)
            try deleteAllRows(TrainingStatusSample.self, in: db)
            try deleteAllRows(DiveReadinessSample.self, in: db)
            try deleteAllRows(Device.self, in: db)
        }

        await DeviceRegistrationStore().forgetDevice()
    }

    private func deleteAllRows<M: Table>(_ type: M.Type, in db: Database) throws {
        try type.delete().execute(db)
    }

    /// Inserts one row into the confined database.
    private static func insertRow<M: Table>(_ row: M, in db: Database) throws where M.QueryOutput == M {
        try M.insert { row }.execute(db)
    }

    private static func findOrCreateExampleDevice(
        in db: Database,
        deviceId: String,
        deviceName: String,
        now: Date
    ) throws -> Device {
        if var device = try findDevice(in: db, deviceId: deviceId) {
            device.lastSyncDate = now
            device.batteryLevel = 82
            try Device.update(device).execute(db)
            return device
        }
        let newDevice = Device(
            deviceId: deviceId,
            name: deviceName,
            lastSyncDate: now,
            batteryLevel: 82
        )
        try Device.insert { newDevice }.execute(db)
        return newDevice
    }

    /// Activity samples for every day of the fetch window at four times of
    /// day. The counters are cumulative within each day, so the last sample
    /// of a day carries the day's totals. Days follow a weekly pattern of
    /// hard, moderate, and rest days with steady step counts and varied
    /// vigorous minutes.
    private func seedActivitySamples(
        calendar: Calendar,
        in db: Database,
        device: Device,
        now: Date,
        random: inout DebugRandom
    ) throws {
        let timesOfDay = [(8, 0.15), (13, 0.45), (18, 0.75), (22, 1.0)]
        for dayOffset in stride(from: debugSeedDaysBack, through: 0, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: now) else { continue }
            let dayStart = calendar.startOfDay(for: day)
            let stepsTotal = 6_500 + random.next(1_500)
            let caloriesTotal = 1_700.0 + Double(random.next(600))
            let activeCaloriesTotal: Int
            let moderateTotal: Int
            let vigorousTotal: Int
            switch debugDayKind(offsetFromToday: -dayOffset) {
            case .rest:
                activeCaloriesTotal = 200 + random.next(100)
                // Rest days still carry light daily-movement minutes: a
                // derived value of 0 is no-data under the read-time
                // derivation (D2), so an explicit zero would leave the
                // day without minutes data and the workload insights
                // could not count it.
                moderateTotal = 8 + random.next(8)
                vigorousTotal = 0
            case .moderate:
                activeCaloriesTotal = 300 + random.next(150)
                moderateTotal = 20 + random.next(11)
                vigorousTotal = 3 + random.next(6)
            case .hard:
                activeCaloriesTotal = 550 + random.next(150)
                moderateTotal = 10 + random.next(6)
                vigorousTotal = 50 + random.next(21)
            }
            let distanceTotal = 4.0 + Double(random.next(40)) / 10.0
            let ascentTotal = 8.0 + Double(random.next(8))
            for (hour, share) in timesOfDay {
                guard
                    let timestamp = calendar.date(
                        bySettingHour: hour, minute: 0, second: 0, of: dayStart
                    ) else { continue }
                try Self.insertRow(ActivitySample(
                    timestamp: timestamp,
                    heartRate: 55 + random.next(96),
                    calories: caloriesTotal * share,
                    activeCalories: Int(Double(activeCaloriesTotal) * share),
                    steps: Int(Double(stepsTotal) * share),
                    distance: distanceTotal * share,
                    ascent: ascentTotal * share,
                    moderateActivityMinutes: Int(Double(moderateTotal) * share),
                    vigorousActivityMinutes: Int(Double(vigorousTotal) * share),
                    deviceID: device.id
                ), in: db)
            }
        }
    }

    /// A night of sleep for every evening of the fetch window: a session with
    /// a hypnogram of stage events that exactly fills the night, plus a
    /// matching assessment entry each morning. Deep sleep sits in the first
    /// third of the night and REM in the second half, with two brief
    /// awakenings. The nights of the comparison window have reduced deep
    /// sleep, and bedtimes vary from night to night.
    private func seedSleep(
        calendar: Calendar,
        in db: Database,
        device: Device,
        now: Date,
        random: inout DebugRandom
    ) throws {
        let baselineTemplate: [(stage: SleepStageEvent.Stage, weight: Double)] = [
            (.light, 0.04), (.deep, 0.13), (.light, 0.07), (.deep, 0.13),
            (.light, 0.09), (.awake, 0.01), (.light, 0.13), (.rem, 0.10),
            (.light, 0.07), (.rem, 0.12), (.light, 0.05), (.awake, 0.01),
            (.rem, 0.08), (.light, 0.02),
        ]
        let recentTemplate: [(stage: SleepStageEvent.Stage, weight: Double)] = [
            (.light, 0.08), (.deep, 0.04), (.light, 0.10), (.deep, 0.04),
            (.light, 0.12), (.awake, 0.01), (.light, 0.16), (.rem, 0.10),
            (.light, 0.09), (.rem, 0.12), (.light, 0.07), (.awake, 0.01),
            (.rem, 0.08), (.light, 0.08),
        ]
        for nightOffset in stride(from: debugSeedDaysBack - 1, through: 0, by: -1) {
            guard
                let evening = calendar.date(byAdding: .day, value: -(nightOffset + 1), to: now),
                let morning = calendar.date(byAdding: .day, value: -nightOffset, to: now) else { continue }
            let eveningStart = calendar.startOfDay(for: evening)
            let morningStart = calendar.startOfDay(for: morning)
            let eveningOffset = -(nightOffset + 1)
            let template = eveningOffset >= 1 - debugComparisonWindowDays ? recentTemplate : baselineTemplate
            let inBed = eveningStart.addingTimeInterval(22 * 3_600 + TimeInterval(random.next(3_601) - 1_800))
            let wake = morningStart.addingTimeInterval(6.75 * 3_600 + TimeInterval(random.next(3_601) - 1_800))
            let nightSeconds = wake.timeIntervalSince(inBed)
            var weights: [Double] = []
            var weightSum = 0.0
            for segment in template {
                let weight = segment.weight * (0.85 + 0.3 * random.nextUnit())
                weights.append(weight)
                weightSum += weight
            }
            var cursor = inBed
            var deepDuration = 0.0
            var lightDuration = 0.0
            var remDuration = 0.0
            var awakeDuration = 0.0
            for (index, segment) in template.enumerated() {
                let isLast = index == template.count - 1
                let rawEnd = isLast ? wake : cursor.addingTimeInterval(nightSeconds * weights[index] / weightSum)
                // Whole-second boundaries round-trip exactly through the
                // millisecond-precision date storage.
                let end = Date(timeIntervalSince1970: rawEnd.timeIntervalSince1970.rounded())
                let duration = end.timeIntervalSince(cursor)
                try Self.insertRow(SleepStageEvent(
                    startDate: cursor,
                    endDate: end,
                    stage: segment.stage,
                    deviceID: device.id
                ), in: db)
                switch segment.stage {
                case .deep: deepDuration += duration
                case .light: lightDuration += duration
                case .rem: remDuration += duration
                case .awake: awakeDuration += duration
                }
                cursor = end
            }
            try Self.insertRow(SleepSession(
                startDate: inBed,
                endDate: wake,
                deepDuration: deepDuration,
                lightDuration: lightDuration,
                remDuration: remDuration,
                awakeDuration: awakeDuration,
                overallScore: 68 + random.next(25),
                deviceID: device.id
            ), in: db)
            try Self.insertRow(SleepAssessmentEntry(
                date: wake,
                overallScore: 60 + random.next(36),
                deepScore: 60 + random.next(36),
                lightScore: 60 + random.next(36),
                remScore: 60 + random.next(36),
                awakeScore: 60 + random.next(36),
                durationScore: 60 + random.next(36),
                qualityScore: 60 + random.next(36),
                recoveryScore: 60 + random.next(36),
                deviceID: device.id
            ), in: db)
        }
    }

    /// Overnight heart-rate rows for every night of the fetch window, hourly
    /// from 23:00 to 05:00, so each night has at least two samples inside the
    /// 22:00–06:00 nocturnal window and the nightly resting heart rate is
    /// computable. The rows carry only a heart rate; the cumulative daily
    /// counters stay on the daytime activity samples.
    private func seedOvernightHeartRates(
        calendar: Calendar,
        in db: Database,
        device: Device,
        now: Date,
        random: inout DebugRandom
    ) throws {
        for nightOffset in stride(from: debugSeedDaysBack - 1, through: 0, by: -1) {
            guard
                let evening = calendar.date(byAdding: .day, value: -(nightOffset + 1), to: now),
                let morning = calendar.date(byAdding: .day, value: -nightOffset, to: now) else { continue }
            let eveningStart = calendar.startOfDay(for: evening)
            let morningStart = calendar.startOfDay(for: morning)
            for hour in [23, 0, 1, 2, 3, 4, 5] {
                let dayStart = hour == 23 ? eveningStart : morningStart
                guard
                    let timestamp = calendar.date(
                        bySettingHour: hour, minute: 0, second: 0, of: dayStart
                    ) else { continue }
                if timestamp > now { continue }
                try Self.insertRow(ActivitySample(
                    timestamp: timestamp,
                    heartRate: 45 + random.next(16),
                    deviceID: device.id
                ), in: db)
            }
        }
    }

    /// Body battery every 30 minutes from midnight for every day of the fetch
    /// window; the level recharges overnight up to full and drains during the
    /// day, with larger drops after the evening sample. Today is seeded up to
    /// `now`.
    private func seedBodyBattery(
        calendar: Calendar,
        in db: Database,
        device: Device,
        now: Date,
        random: inout DebugRandom
    ) throws {
        for dayOffset in stride(from: debugSeedDaysBack, through: 0, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: now) else { continue }
            let dayStart = calendar.startOfDay(for: day)
            var level = 72 + random.next(8)
            for slot in 0..<48 {
                guard let timestamp = calendar.date(byAdding: .minute, value: slot * 30, to: dayStart) else {
                    continue
                }
                if dayOffset == 0 && timestamp > now { break }
                let hour = calendar.component(.hour, from: timestamp)
                if hour < 7 {
                    level = min(100, level + 2 + random.next(2))
                } else if hour < 18 {
                    level = max(5, level - random.next(2))
                } else {
                    level = max(5, level - (1 + random.next(2)))
                }
                try Self.insertRow(BodyBatterySample(timestamp: timestamp, level: level, deviceID: device.id), in: db)
            }
        }
    }

    /// Stress every 30 minutes during the day with morning and evening peaks,
    /// plus a few low overnight values, for every day of the fetch window.
    /// Today is seeded up to `now`.
    private func seedStress(
        calendar: Calendar,
        in db: Database,
        device: Device,
        now: Date,
        random: inout DebugRandom
    ) throws {
        for dayOffset in stride(from: debugSeedDaysBack, through: 0, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: now) else { continue }
            let dayStart = calendar.startOfDay(for: day)
            for hour in [1, 3, 5] {
                guard let timestamp = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: dayStart) else {
                    continue
                }
                if dayOffset == 0 && timestamp > now { continue }
                try Self.insertRow(StressSample(
                    timestamp: timestamp,
                    value: 5 + random.next(16),
                    deviceID: device.id
                ), in: db)
            }
            for slot in 14..<48 {
                guard let timestamp = calendar.date(byAdding: .minute, value: slot * 30, to: dayStart) else {
                    continue
                }
                if dayOffset == 0 && timestamp > now { break }
                let hour = calendar.component(.hour, from: timestamp)
                var value = 20 + random.next(45)
                if (8..<10).contains(hour) || (17..<20).contains(hour) {
                    value += 10 + random.next(7)
                }
                try Self.insertRow(StressSample(
                    timestamp: timestamp,
                    value: min(80, value),
                    deviceID: device.id
                ), in: db)
            }
        }
    }

    /// Hourly HRV samples during the night (23:00 to 05:00) for every night
    /// of the fetch window (the dashboard still reads raw samples), plus one
    /// summary entry per day with an ordered baseline range. The summary's
    /// `lastNightAverage` — the value the insights pipeline reads — is
    /// suppressed-aware: nights of the comparison window that follow a hard
    /// training day by one or two days get a suppressed value.
    private func seedHrv(
        calendar: Calendar,
        in db: Database,
        device: Device,
        now: Date,
        random: inout DebugRandom
    ) throws {
        for nightOffset in stride(from: debugSeedDaysBack - 1, through: 0, by: -1) {
            guard
                let evening = calendar.date(byAdding: .day, value: -(nightOffset + 1), to: now),
                let morning = calendar.date(byAdding: .day, value: -nightOffset, to: now) else { continue }
            let eveningStart = calendar.startOfDay(for: evening)
            let morningStart = calendar.startOfDay(for: morning)
            let suppressed = isSuppressedDebugNight(eveningOffset: -(nightOffset + 1))
            for hour in [23, 0, 1, 2, 3, 4, 5] {
                let dayStart = hour == 23 ? eveningStart : morningStart
                guard
                    let timestamp = calendar.date(
                        bySettingHour: hour, minute: 0, second: 0, of: dayStart
                    ) else { continue }
                if timestamp > now { continue }
                let value = suppressed
                    ? 25.0 + Double(random.next(11))
                    : 45.0 + Double(random.next(16))
                try Self.insertRow(HrvSample(timestamp: timestamp, value: value, deviceID: device.id), in: db)
            }
        }
        for dayOffset in stride(from: debugSeedDaysBack, through: 0, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: now) else { continue }
            let dayStart = calendar.startOfDay(for: day)
            // The entry dated day D reports the night of evening D-1.
            let suppressed = isSuppressedDebugNight(eveningOffset: -dayOffset - 1)
            let weeklyAverage = 45.0 + Double(random.next(16))
            try Self.insertRow(HrvSummaryEntry(
                date: dayStart,
                weeklyAverage: weeklyAverage,
                lastNightAverage: suppressed
                    ? 25.0 + Double(random.next(11))
                    : 55.0 + Double(random.next(11)),
                baselineLowUpper: weeklyAverage - 10,
                baselineBalancedLower: weeklyAverage - 5,
                baselineBalancedUpper: weeklyAverage + 10,
                deviceID: device.id
            ), in: db)
        }
    }

    /// One morning-dated resting heart-rate entry per night of the fetch
    /// window, carrying the watch-reported nightly resting value the
    /// insights pipeline reads. Entries dated after `now` (today's morning
    /// when seeding early) are skipped rather than fabricated.
    private func seedRestingHeartRates(
        calendar: Calendar,
        in db: Database,
        device: Device,
        now: Date,
        random: inout DebugRandom
    ) throws {
        for nightOffset in stride(from: debugSeedDaysBack - 1, through: 0, by: -1) {
            guard let morning = calendar.date(byAdding: .day, value: -nightOffset, to: now) else { continue }
            let morningStart = calendar.startOfDay(for: morning)
            guard
                let timestamp = calendar.date(
                    bySettingHour: 8, minute: 0, second: 0, of: morningStart
                ) else { continue }
            if timestamp > now { continue }
            try Self.insertRow(RestingHeartRateEntry(
                date: timestamp,
                restingHeartRate: 45 + random.next(16),
                deviceID: device.id
            ), in: db)
        }
    }
}

/// Number of trailing days of example data, matching the insight fetch
/// window so the seeded store always covers a complete baseline.
private let debugSeedDaysBack = InsightData.fetchDaysBack

/// Length in days of the insight comparison window (the trailing week).
private let debugComparisonWindowDays = 7

/// Weekly training pattern of a day.
private enum DebugDayKind {
    case rest
    case moderate
    case hard
}

/// Weekly training pattern of the day `offsetFromToday` days from today
/// (negative for past days): each residue class of the offset modulo 7 is one
/// weekday of the pattern — residues 1 and 5 are hard days, 0 and 4 are rest
/// days, and the remaining residues are moderate days.
private func debugDayKind(offsetFromToday: Int) -> DebugDayKind {
    let residue = ((offsetFromToday % 7) + 7) % 7
    switch residue {
    case 1, 5: return .hard
    case 0, 4: return .rest
    default: return .moderate
    }
}

/// True for nights of the comparison window (evening day within the trailing
/// week) that follow a hard training day by one or two days; their HRV is
/// seeded suppressed.
private func isSuppressedDebugNight(eveningOffset: Int) -> Bool {
    guard eveningOffset >= 1 - debugComparisonWindowDays else { return false }
    return debugDayKind(offsetFromToday: eveningOffset - 1) == .hard
        || debugDayKind(offsetFromToday: eveningOffset - 2) == .hard
}

/// Deterministic pseudo-random generator (LCG) so the seeded example data is
/// stable across runs and tests.
private struct DebugRandom {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    /// Next value in `0..<upperBound`.
    mutating func next(_ upperBound: Int) -> Int {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Int((state >> 33) % UInt64(upperBound))
    }

    /// Next value in `[0, 1)`.
    mutating func nextUnit() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(state >> 33) / Double(UInt64.max >> 33)
    }
}
#endif
