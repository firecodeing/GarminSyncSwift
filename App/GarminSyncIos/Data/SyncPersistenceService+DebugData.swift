import Foundation

#if canImport(SwiftData)
#if DEBUG
import GarminCore
import Persistence
import SwiftData

extension SyncPersistenceService {
    /// UUID string of the registered device, or nil when no device is
    /// registered. The debug menu uses it to disable seeding. The registration
    /// store is Main-actor-isolated until the stores phase, so the read hops
    /// there.
    var registeredDeviceId: String? {
        get async {
            await MainActor.run { DeviceRegistrationStore().lastConnectedDeviceId?.uuidString }
        }
    }

    /// Seeds example data for the registered device. Returns false when no
    /// device is registered, in which case nothing is inserted.
    func insertExampleDataForRegisteredDevice(now: Date = Date()) async -> Bool {
        guard let deviceId = await registeredDeviceId else { return false }
        await insertExampleData(deviceId: deviceId, deviceName: "Example Watch", now: now)
        return true
    }

    /// Inserts example data for the given device covering the full insight
    /// fetch window: daily activity samples with cumulative daily counters,
    /// body battery, stress and HRV summary entries for every day, one sleep
    /// session with a hypnogram of stage events and a morning assessment per
    /// night, nightly HRV samples, and overnight heart-rate rows so the
    /// nightly resting heart rate is computable.
    func insertExampleData(deviceId: String, deviceName: String, now: Date) async {
        let calendar = Calendar.current
        guard let device = findOrCreateExampleDevice(deviceId: deviceId, deviceName: deviceName, now: now) else {
            return
        }
        var random = DebugRandom(seed: 0x5EED)
        seedActivitySamples(calendar: calendar, device: device, now: now, random: &random)
        seedSleep(calendar: calendar, device: device, now: now, random: &random)
        seedOvernightHeartRates(calendar: calendar, device: device, now: now, random: &random)
        seedBodyBattery(calendar: calendar, device: device, now: now, random: &random)
        seedStress(calendar: calendar, device: device, now: now, random: &random)
        seedHrv(calendar: calendar, device: device, now: now, random: &random)
        try? modelContext.save()
    }

    /// Deletes every row of every registered model, then saves. Also clears
    /// the remaining local storage: the device registration keys and the
    /// debug logging toggle in `UserDefaults`, and the debug log files.
    /// Destructive: only reachable from the debug menu behind a confirmation
    /// dialog.
    func clearAllData() async throws {
        try deleteAllRows(ActivitySample.self)
        try deleteAllRows(Workout.self)
        try deleteAllRows(WorkoutLap.self)
        try deleteAllRows(ActivityRecord.self)
        try deleteAllRows(SleepSession.self)
        try deleteAllRows(SleepStageEvent.self)
        try deleteAllRows(PaiScore.self)
        try deleteAllRows(StressSample.self)
        try deleteAllRows(BodyBatterySample.self)
        try deleteAllRows(Spo2Sample.self)
        try deleteAllRows(RespirationRateSample.self)
        try deleteAllRows(HrvSample.self)
        try deleteAllRows(RestingHeartRateEntry.self)
        try deleteAllRows(RestingMetabolicRateEntry.self)
        try deleteAllRows(SleepAssessmentEntry.self)
        try deleteAllRows(NapEntry.self)
        try deleteAllRows(SleepDisruptionEntry.self)
        try deleteAllRows(HrvSummaryEntry.self)
        try deleteAllRows(WeightEntry.self)
        try deleteAllRows(BloodPressureEntry.self)
        try deleteAllRows(Device.self)
        try modelContext.save()

        await DeviceRegistrationStore().forgetDevice()
        UserDefaults.standard.removeObject(forKey: DebugLogRecorder.enabledDefaultsKey)
        DebugLogRecorder.shared.clear()
    }

    private func deleteAllRows<M: PersistentModel>(_ type: M.Type) throws {
        let rows = try modelContext.fetch(FetchDescriptor<M>())
        for row in rows {
            modelContext.delete(row)
        }
    }

    private func findOrCreateExampleDevice(deviceId: String, deviceName: String, now: Date) -> Device? {
        let descriptor = FetchDescriptor<Device>()
        guard let device = try? modelContext.fetch(descriptor).first(where: { $0.deviceId == deviceId }) else {
            let newDevice = Device(
                deviceId: deviceId,
                name: deviceName,
                lastSyncDate: now,
                batteryLevel: 82
            )
            modelContext.insert(newDevice)
            return newDevice
        }
        device.lastSyncDate = now
        device.batteryLevel = 82
        return device
    }

    /// Activity samples for every day of the fetch window at four times of
    /// day. The counters are cumulative within each day, so the last sample
    /// of a day carries the day's totals. Days follow a weekly pattern of
    /// hard, moderate, and rest days with steady step counts and varied
    /// vigorous minutes.
    private func seedActivitySamples(calendar: Calendar, device: Device, now: Date, random: inout DebugRandom) {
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
                moderateTotal = 0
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
                modelContext.insert(ActivitySample(
                    timestamp: timestamp,
                    heartRate: 55 + random.next(96),
                    calories: caloriesTotal * share,
                    activeCalories: Int(Double(activeCaloriesTotal) * share),
                    steps: Int(Double(stepsTotal) * share),
                    distance: distanceTotal * share,
                    ascent: ascentTotal * share,
                    moderateActivityMinutes: Int(Double(moderateTotal) * share),
                    vigorousActivityMinutes: Int(Double(vigorousTotal) * share),
                    device: device
                ))
            }
        }
    }

    /// A night of sleep for every evening of the fetch window: a session with
    /// a hypnogram of stage events that exactly fills the night, plus a
    /// matching assessment entry each morning. Deep sleep sits in the first
    /// third of the night and REM in the second half, with two brief
    /// awakenings. The nights of the comparison window have reduced deep
    /// sleep, and bedtimes vary from night to night.
    private func seedSleep(calendar: Calendar, device: Device, now: Date, random: inout DebugRandom) {
        let baselineTemplate: [(stage: String, weight: Double)] = [
            ("light", 0.04), ("deep", 0.13), ("light", 0.07), ("deep", 0.13),
            ("light", 0.09), ("awake", 0.01), ("light", 0.13), ("rem", 0.10),
            ("light", 0.07), ("rem", 0.12), ("light", 0.05), ("awake", 0.01),
            ("rem", 0.08), ("light", 0.02),
        ]
        let recentTemplate: [(stage: String, weight: Double)] = [
            ("light", 0.08), ("deep", 0.04), ("light", 0.10), ("deep", 0.04),
            ("light", 0.12), ("awake", 0.01), ("light", 0.16), ("rem", 0.10),
            ("light", 0.09), ("rem", 0.12), ("light", 0.07), ("awake", 0.01),
            ("rem", 0.08), ("light", 0.08),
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
                let end = isLast ? wake : cursor.addingTimeInterval(nightSeconds * weights[index] / weightSum)
                let duration = end.timeIntervalSince(cursor)
                modelContext.insert(SleepStageEvent(
                    startDate: cursor,
                    endDate: end,
                    stage: segment.stage,
                    device: device
                ))
                switch segment.stage {
                case "deep": deepDuration += duration
                case "light": lightDuration += duration
                case "rem": remDuration += duration
                case "awake": awakeDuration += duration
                default: break
                }
                cursor = end
            }
            modelContext.insert(SleepSession(
                startDate: inBed,
                endDate: wake,
                deepDuration: deepDuration,
                lightDuration: lightDuration,
                remDuration: remDuration,
                awakeDuration: awakeDuration,
                overallScore: 68 + random.next(25),
                device: device
            ))
            modelContext.insert(SleepAssessmentEntry(
                date: wake,
                overallScore: 60 + random.next(36),
                deepScore: 60 + random.next(36),
                lightScore: 60 + random.next(36),
                remScore: 60 + random.next(36),
                awakeScore: 60 + random.next(36),
                durationScore: 60 + random.next(36),
                qualityScore: 60 + random.next(36),
                recoveryScore: 60 + random.next(36),
                device: device
            ))
        }
    }

    /// Overnight heart-rate rows for every night of the fetch window, hourly
    /// from 23:00 to 05:00, so each night has at least two samples inside the
    /// 22:00–06:00 nocturnal window and the nightly resting heart rate is
    /// computable. The rows carry only a heart rate; the cumulative daily
    /// counters stay on the daytime activity samples.
    private func seedOvernightHeartRates(calendar: Calendar, device: Device, now: Date, random: inout DebugRandom) {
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
                modelContext.insert(ActivitySample(
                    timestamp: timestamp,
                    heartRate: 45 + random.next(16),
                    device: device
                ))
            }
        }
    }

    /// Body battery every 30 minutes from midnight for every day of the fetch
    /// window; the level recharges overnight up to full and drains during the
    /// day, with larger drops after the evening sample. Today is seeded up to
    /// `now`.
    private func seedBodyBattery(calendar: Calendar, device: Device, now: Date, random: inout DebugRandom) {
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
                modelContext.insert(BodyBatterySample(timestamp: timestamp, level: level, device: device))
            }
        }
    }

    /// Stress every 30 minutes during the day with morning and evening peaks,
    /// plus a few low overnight values, for every day of the fetch window.
    /// Today is seeded up to `now`.
    private func seedStress(calendar: Calendar, device: Device, now: Date, random: inout DebugRandom) {
        for dayOffset in stride(from: debugSeedDaysBack, through: 0, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: now) else { continue }
            let dayStart = calendar.startOfDay(for: day)
            for hour in [1, 3, 5] {
                guard let timestamp = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: dayStart) else {
                    continue
                }
                if dayOffset == 0 && timestamp > now { continue }
                modelContext.insert(StressSample(
                    timestamp: timestamp,
                    value: 5 + random.next(16),
                    device: device
                ))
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
                modelContext.insert(StressSample(
                    timestamp: timestamp,
                    value: min(80, value),
                    device: device
                ))
            }
        }
    }

    /// Hourly HRV samples during the night (23:00 to 05:00) for every night
    /// of the fetch window, plus one summary entry per day with an ordered
    /// baseline range. Nights of the comparison window that follow a hard
    /// training day by one or two days get a suppressed HRV value.
    private func seedHrv(calendar: Calendar, device: Device, now: Date, random: inout DebugRandom) {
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
                modelContext.insert(HrvSample(timestamp: timestamp, value: value, device: device))
            }
        }
        for dayOffset in stride(from: debugSeedDaysBack, through: 0, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: now) else { continue }
            let dayStart = calendar.startOfDay(for: day)
            let weeklyAverage = 45.0 + Double(random.next(16))
            modelContext.insert(HrvSummaryEntry(
                date: dayStart,
                weeklyAverage: weeklyAverage,
                lastNightAverage: 40.0 + Double(random.next(31)),
                baselineLowUpper: weeklyAverage - 10,
                baselineBalancedLower: weeklyAverage - 5,
                baselineBalancedUpper: weeklyAverage + 10,
                device: device
            ))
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
#endif
