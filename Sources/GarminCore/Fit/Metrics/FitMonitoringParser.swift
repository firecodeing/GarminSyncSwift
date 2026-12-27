/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift port for garmin_sync_ios.

 This file is part of Gadgetbridge, ported under the terms of the
 GNU Affero General Public License as published by the Free Software
 Foundation, either version 3 of the License, or (at your option) any
 later version.

 This program is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU Affero General Public License for more details.

 You should have received a copy of the GNU Affero General Public License
 along with this program.  If not, see <https://www.gnu.org/licenses/>. */

import FITSwiftSDK
import Foundation
import GarminEntities

public final class FitMonitoringParser {
    public private(set) var samples: [FitMonitoringSample] = []
    public private(set) var restingHeartRates: [FitRestingHeartRateSample] = []
    public private(set) var restingMetabolicRates: [FitRestingMetabolicRateSample] = []
    public private(set) var stresses: [FitStressSample] = []
    public private(set) var bodyBatterySamples: [FitBodyBatterySample] = []
    public private(set) var spo2Samples: [FitSpo2Sample] = []
    public private(set) var respirationRateSamples: [FitRespirationRateSample] = []
    public private(set) var hrvSamples: [FitHrvSample] = []
    public private(set) var heartRateSamples: [FitHeartRateSample] = []
    public private(set) var batterySamples: [FitBatterySample] = []
    public private(set) var vo2MaxSamples: [FitVo2MaxSample] = []
    public private(set) var hillScores: [FitHillScoreSample] = []
    public private(set) var trainingReadinessSamples: [FitTrainingReadinessSample] = []
    public private(set) var recoveryTimeSamples: [FitRecoveryTimeSample] = []
    public private(set) var enduranceScoreSamples: [FitEnduranceScoreSample] = []
    public private(set) var functionalMetricsSamples: [FitFunctionalMetricsSample] = []
    public private(set) var trainingStatusSamples: [FitTrainingStatusSample] = []
    public private(set) var diveReadinessSamples: [FitDiveReadinessSample] = []

    public var data: FitMonitoringData {
        FitMonitoringData(
            samples: samples,
            restingHeartRates: restingHeartRates,
            restingMetabolicRates: restingMetabolicRates,
            stresses: stresses,
            bodyBatterySamples: bodyBatterySamples,
            spo2Samples: spo2Samples,
            respirationRateSamples: respirationRateSamples,
            hrvSamples: hrvSamples,
            batterySamples: batterySamples,
            vo2MaxSamples: vo2MaxSamples,
            hillScores: hillScores,
            trainingReadinessSamples: trainingReadinessSamples,
            recoveryTimeSamples: recoveryTimeSamples,
            enduranceScoreSamples: enduranceScoreSamples,
            functionalMetricsSamples: functionalMetricsSamples,
            trainingStatusSamples: trainingStatusSamples,
            diveReadinessSamples: diveReadinessSamples,
            heartRateSamples: heartRateSamples
        )
    }

    /// The running reference timestamp of the file stream: the last
    /// timestamp any message carried (Gadgetbridge's `currentTimestamp`
    /// threading). Monitoring, resting-HR and stress messages update
    /// it; records without their own time resolve against it.
    private var lastMonitoringTimestamp: Date?

    public init() {}

    public func parse(_ data: [UInt8]) throws {
        monitoringRecords = []
        let decoder = Decoder(stream: InputStream(data: Data(data)))
        let broadcaster = MesgBroadcaster()
        decoder.addMesgListener(broadcaster)
        broadcaster.addListener(self as MonitoringMesgListener)
        broadcaster.addListener(self as MonitoringHrDataMesgListener)
        broadcaster.addListener(self as MonitoringInfoMesgListener)
        broadcaster.addListener(self as StressLevelMesgListener)
        broadcaster.addListener(self as Spo2DataMesgListener)
        broadcaster.addListener(self as RespirationRateMesgListener)
        broadcaster.addListener(self as HrvValueMesgListener)
        broadcaster.addListener(self as BeatIntervalsMesgListener)
        broadcaster.addListener(self as BatteryMesgListener)
        broadcaster.addListener(self as MaxMetDataMesgListener)
        broadcaster.addListener(self as MesgListener)
        try decoder.read()
        constructMonitoringSamples()
    }

    /// One buffered monitoring record, awaiting the end-of-file GB-style
    /// construction: records sharing a resolved timestamp are merged into
    /// a single sample (Gadgetbridge's `activitySamplesPerTimestamp`).
    private struct MonitoringRecord {
        let date: Date?
        /// The computed activity-type bucket (Gadgetbridge's
        /// `getComputedActivityType`): the activityType field, else
        /// currentActivityTypeIntensity & 0x1F; nil shares the
        /// NOT_MEASURED bucket.
        let activityType: Int?
        let heartRate: UInt8?
        let calories: UInt16?
        let activeCalories: UInt16?
        let cycles: Double?
        let distance: Double?
        let activeTime: Double?
        let ascent: Double?
        let descent: Double?
        let moderateActivityMinutes: UInt16?
        let vigorousActivityMinutes: UInt16?
    }

    /// The monitoring records of the file being parsed, in file order.
    private var monitoringRecords: [MonitoringRecord] = []

    private func resolvedDate(mesg: MonitoringMesg) -> Date? {
        if let timestamp = mesg.getTimestamp() {
            let date = timestamp.date
            lastMonitoringTimestamp = date
            return date
        }

        if let timestamp16 = mesg.getTimestamp16(), let last = lastMonitoringTimestamp {
            let reference = GarminTimeUtils.dateToGarminTimestamp(last)
            var timeDiff = Int(timestamp16) - Int(reference & 0xFFFF)
            if timeDiff < -32_768 {
                timeDiff += 65_536
            } else if timeDiff > 32_768 {
                timeDiff -= 65_536
            }
            let date = last.addingTimeInterval(TimeInterval(timeDiff))
            lastMonitoringTimestamp = date
            return date
        }

        if let last = lastMonitoringTimestamp {
            return last
        }
        return nil
    }

    private func handleMonitoring(_ mesg: MonitoringMesg) {
        // Steps come from the main cycles field (field 3, profile scale 2):
        // the SDK subfield getter gates on the activityType field, which
        // totals files often omit, and Gadgetbridge derives steps the same
        // way (round(cycles * 2)). When the subfield gate passes both
        // derivations read the same raw value.
        monitoringRecords.append(MonitoringRecord(
            date: resolvedDate(mesg: mesg),
            activityType: Self.computedActivityType(mesg),
            heartRate: mesg.getHeartRate(),
            calories: mesg.getCalories(),
            activeCalories: mesg.getActiveCalories(),
            cycles: mesg.getCycles(),
            distance: mesg.getDistance(),
            activeTime: mesg.getActiveTime(),
            ascent: mesg.getAscent(),
            descent: mesg.getDescent(),
            moderateActivityMinutes: mesg.getModerateActivityMinutes(),
            vigorousActivityMinutes: mesg.getVigorousActivityMinutes()
        ))
    }

    /// The activity-type bucket of a monitoring record, Gadgetbridge's
    /// `getComputedActivityType`: the activityType field when present,
    /// else currentActivityTypeIntensity & 0x1F; nil when the record
    /// carries neither (those records share the NOT_MEASURED bucket).
    /// The typed SDK getters gate on the field's declared base type, so
    /// the generic field accessor is the fallback for other widths — and
    /// for activityType values outside the SDK enum (read raw, as
    /// Gadgetbridge does).
    private static func computedActivityType(_ mesg: MonitoringMesg) -> Int? {
        if let activityType = mesg.getActivityType(), activityType != .invalid {
            return Int(activityType.rawValue)
        }
        if let raw = numericFieldValue(mesg, fieldNum: MonitoringMesg.activityTypeFieldNum) {
            return Int(raw)
        }
        if let intensity = mesg.getCurrentActivityTypeIntensity() {
            return Int(intensity & 0x1F)
        }
        if let raw = numericFieldValue(mesg, fieldNum: MonitoringMesg.currentActivityTypeIntensityFieldNum) {
            return Int(raw & 0x1F)
        }
        return nil
    }

    /// GB-style construction of the monitoring samples from the buffered
    /// records: the records are grouped by resolved timestamp and each
    /// group emits ONE sample, ascending by timestamp (Gadgetbridge's
    /// `activitySamplesPerTimestamp`). Per activity type the latest
    /// cycles, distance and activeCalories are kept — Gadgetbridge's
    /// `stepsPerActivity`/`distancePerActivity`/`caloriesPerActivity`
    /// maps, which run across the whole file because Garmin reports
    /// cumulative per-activity counters — and summed across activity
    /// types; the remaining additive fields are summed across the
    /// group's records and the heart rate is the last non-null value.
    /// Constructed samples carrying no values at all are skipped (GB's
    /// "ignore empty samples").
    private func constructMonitoringSamples() {
        var recordsByDate: [Date?: [MonitoringRecord]] = [:]
        for record in monitoringRecords {
            recordsByDate[record.date, default: []].append(record)
        }
        // Gadgetbridge's per-activity cumulative maps, keyed by the
        // computed activity-type bucket (nil = the NOT_MEASURED bucket).
        var cyclesPerActivity: [Int?: Double] = [:]
        var distancePerActivity: [Int?: Double] = [:]
        var caloriesPerActivity: [Int?: Int] = [:]
        let dates = recordsByDate.keys.sorted { lhs, rhs in
            switch (lhs, rhs) {
            case (let left?, let right?): return left < right
            case (nil, nil): return false
            case (nil, _): return true
            case (_, nil): return false
            }
        }
        for date in dates {
            var heartRate: UInt8?
            var calories: UInt16?
            var activeTime: Double?
            var ascent: Double?
            var descent: Double?
            var cyclesSum: Double?
            var moderateMinutes: UInt16?
            var vigorousMinutes: UInt16?
            for record in recordsByDate[date] ?? [] {
                if let value = record.heartRate {
                    heartRate = value
                }
                Self.accumulate(&calories, record.calories)
                Self.accumulate(&activeTime, record.activeTime)
                Self.accumulate(&ascent, record.ascent)
                Self.accumulate(&descent, record.descent)
                Self.accumulate(&cyclesSum, record.cycles)
                Self.accumulate(&moderateMinutes, record.moderateActivityMinutes)
                Self.accumulate(&vigorousMinutes, record.vigorousActivityMinutes)
                if let value = record.cycles {
                    cyclesPerActivity[record.activityType] = value
                }
                if let value = record.distance {
                    distancePerActivity[record.activityType] = value
                }
                if let value = record.activeCalories {
                    caloriesPerActivity[record.activityType] = Int(value)
                }
            }
            let steps: UInt32?
            if cyclesPerActivity.isEmpty {
                steps = nil
            } else {
                steps = UInt32((cyclesPerActivity.values.reduce(0, +) * 2).rounded())
            }
            let distance = distancePerActivity.isEmpty
                ? nil
                : distancePerActivity.values.reduce(0, +)
            let activeCalories = caloriesPerActivity.isEmpty
                ? nil
                : UInt16(clamping: caloriesPerActivity.values.reduce(0, +))
            let sample = FitMonitoringSample(
                date: date,
                heartRate: heartRate,
                calories: calories,
                activeCalories: activeCalories,
                steps: steps,
                distance: distance,
                cycles: cyclesSum,
                activeTime: activeTime,
                ascent: ascent,
                descent: descent,
                moderateActivityMinutes: moderateMinutes,
                vigorousActivityMinutes: vigorousMinutes
            )
            // Ignore empty samples: a constructed sample carrying no
            // values at all produces no output.
            let isEmpty = sample.heartRate == nil && sample.calories == nil
                && sample.activeCalories == nil && sample.steps == nil
                && sample.distance == nil && sample.cycles == nil
                && sample.activeTime == nil && sample.ascent == nil
                && sample.descent == nil && sample.moderateActivityMinutes == nil
                && sample.vigorousActivityMinutes == nil
            guard !isEmpty else { continue }
            samples.append(sample)
        }
    }

    /// Adds an optional value to an optional running sum: nil stays nil
    /// until a value arrives.
    private static func accumulate<T: Numeric>(_ sum: inout T?, _ value: T?) {
        guard let value else { return }
        sum = (sum ?? .zero) + value
    }

    private func handleRestingHeartRate(_ mesg: MonitoringHrDataMesg) {
        if let date = mesg.getTimestamp()?.date {
            lastMonitoringTimestamp = date
        }
        let restingHeartRate = mesg.getRestingHeartRate()
        let currentDayRestingHeartRate = mesg.getCurrentDayRestingHeartRate()
        guard restingHeartRate != nil || currentDayRestingHeartRate != nil else {
            return
        }
        restingHeartRates.append(FitRestingHeartRateSample(
            date: mesg.getTimestamp()?.date,
            restingHeartRate: restingHeartRate,
            currentDayRestingHeartRate: currentDayRestingHeartRate
        ))
    }

    private func handleMonitoringInfo(_ mesg: MonitoringInfoMesg) {
        guard let restingMetabolicRate = mesg.getRestingMetabolicRate() else {
            return
        }
        restingMetabolicRates.append(FitRestingMetabolicRateSample(
            date: mesg.getTimestamp()?.date,
            restingMetabolicRate: restingMetabolicRate
        ))
    }

    private func handleStressLevel(_ mesg: StressLevelMesg) {
        // The timestamp resolution threads the file's running reference
        // (Gadgetbridge's `currentTimestamp`): the stress message's own
        // time field wins; a message without one resolves against the
        // last timestamp any message of the file carried, so a series
        // of stress messages between two monitoring records keeps
        // distinct, ordered times instead of collapsing to one.
        let timestamp = Self.stressTimestamp(mesg) ?? lastMonitoringTimestamp
        if let timestamp {
            lastMonitoringTimestamp = timestamp
        }
        if let value = mesg.getStressLevelValue() {
            stresses.append(FitStressSample(timestamp: timestamp, value: value))
        }
        // Field 3 (body energy / body battery) is not typed in the SDK profile,
        // so it is read through the generic field accessor.
        if let level = Self.bodyEnergy(from: mesg) {
            bodyBatterySamples.append(FitBodyBatterySample(timestamp: timestamp, level: level))
        }
    }

    /// The stress message's timestamp: the stress-level time field
    /// (field 1), read as whatever numeric type the file declares —
    /// the typed SDK getter only accepts uint32, and real watches may
    /// declare other widths — then the message's own timestamp field
    /// (253). Nil when the message carries neither; the caller then
    /// resolves against the file's running reference timestamp.
    private static func stressTimestamp(_ mesg: StressLevelMesg) -> Date? {
        if let seconds = numericFieldValue(mesg, fieldNum: 1) ?? numericFieldValue(mesg, fieldNum: 253) {
            return DateTime(timestamp: seconds).date
        }
        return nil
    }

    /// The FIT-epoch seconds of a numeric field, robust to every base
    /// type the file may declare; nil when the field is absent.
    private static func numericFieldValue(_ mesg: Mesg, fieldNum: UInt8) -> UInt32? {
        guard let raw = mesg.getFieldValue(fieldNum: fieldNum) else { return nil }
        if let value = raw as? UInt32 { return value }
        if let value = raw as? UInt16 { return UInt32(value) }
        if let value = raw as? UInt8 { return UInt32(value) }
        if let value = raw as? Int32 { return UInt32(bitPattern: value) }
        if let value = raw as? Int16 { return UInt32(UInt16(bitPattern: value)) }
        if let value = raw as? Int8 { return UInt32(UInt8(bitPattern: value)) }
        if let value = raw as? Int64 { return UInt32(truncatingIfNeeded: value) }
        if let value = raw as? UInt64 { return UInt32(truncatingIfNeeded: value) }
        if let value = raw as? NSNumber { return value.uint32Value }
        return nil
    }

    /// The body energy (body battery percentage) of field 3, robust to
    /// every base type a watch may declare for the field: the integer
    /// base types directly, float/double values (the SDK applies a
    /// field's scale/offset as a Double), and NSNumber as the catch-all.
    /// Nil when the field is absent.
    private static func bodyEnergy(from mesg: StressLevelMesg) -> Int? {
        guard let raw = mesg.getFieldValue(fieldNum: 3) else { return nil }
        if let value = raw as? Int8 { return Int(value) }
        if let value = raw as? UInt8 { return Int(value) }
        if let value = raw as? Int16 { return Int(value) }
        if let value = raw as? UInt16 { return Int(value) }
        if let value = raw as? Int32 { return Int(value) }
        if let value = raw as? UInt32 { return Int(value) }
        if let value = raw as? Int64 { return Int(value) }
        if let value = raw as? UInt64 { return Int(value) }
        if let value = raw as? Double { return Int(value.rounded()) }
        if let value = raw as? Float { return Int(value.rounded()) }
        if let value = raw as? NSNumber { return value.intValue }
        return nil
    }

    private func handleSpo2Data(_ mesg: Spo2DataMesg) {
        spo2Samples.append(FitSpo2Sample(
            timestamp: mesg.getTimestamp()?.date,
            reading: mesg.getReadingSpo2(),
            confidence: mesg.getReadingConfidence(),
            mode: FitEnumMapping.map(mesg.getMode())
        ))
    }

    private func handleRespirationRate(_ mesg: RespirationRateMesg) {
        respirationRateSamples.append(FitRespirationRateSample(
            timestamp: mesg.getTimestamp()?.date,
            rate: mesg.getRespirationRate()
        ))
    }

    private func handleHrvValue(_ mesg: HrvValueMesg) {
        hrvSamples.append(FitHrvSample(timestamp: mesg.getTimestamp()?.date, value: mesg.getValue()))
    }

    private func handleBeatIntervals(_ mesg: BeatIntervalsMesg) {
        let timestamp = mesg.getTimestamp()?.date
        for index in 0..<Int(mesg.getNumTime()) {
            guard let interval = mesg.getTime(index: index) else { continue }
            hrvSamples.append(FitHrvSample(timestamp: timestamp, value: Double(interval)))
        }
    }

    private func handleBattery(_ mesg: BatteryMesg) {
        batterySamples.append(FitBatterySample(
            timestamp: mesg.getTimestamp()?.date,
            capacity: mesg.getCapacity()
        ))
    }

    // MARK: - Additional metric messages (Gadgetbridge generic metrics)

    /// `max_met_data` (global 229, typed): vo2Max through the typed getter
    /// (which applies the profile scale), category through the typed getter
    /// mapped to the `GarminEntities` copy so an unknown raw value maps to
    /// nil. The timestamp resolves from the message's update_time, then the
    /// file's running reference (the message carries no field 253).
    private func handleMaxMetData(_ mesg: MaxMetDataMesg) {
        let date: Date?
        if let updateTime = mesg.getUpdateTime() {
            date = updateTime.date
            lastMonitoringTimestamp = date
        } else {
            date = lastMonitoringTimestamp
        }
        guard let date else { return }
        // Gadgetbridge's `addMetric` filter: vo2Max <= 0 or NaN drops the record.
        guard let vo2Max = mesg.getVo2Max(), vo2Max > 0 else { return }
        vo2MaxSamples.append(FitVo2MaxSample(
            timestamp: date,
            vo2Max: vo2Max,
            category: FitEnumMapping.map(mesg.getMaxMetCategory())
        ))
    }

    /// `hill_score` (global 402).
    private func handleHillScore(_ mesg: Mesg) {
        guard let date = resolvedGenericDate(mesg: mesg) else { return }
        let hillScore = Self.filteredMetricValue(mesg, fieldNum: 0)
        let hillStrength = Self.filteredMetricValue(mesg, fieldNum: 1)
        let hillEndurance = Self.filteredMetricValue(mesg, fieldNum: 2)
        let level = Self.rawIntValue(mesg, fieldNum: 4)
        guard hillScore != nil || hillStrength != nil || hillEndurance != nil || level != nil else { return }
        hillScores.append(FitHillScoreSample(
            timestamp: date,
            hillEndurance: hillEndurance,
            hillScore: hillScore,
            hillStrength: hillStrength,
            level: level
        ))
    }

    /// `training_readiness` (global 369).
    private func handleTrainingReadiness(_ mesg: Mesg) {
        guard let date = resolvedGenericDate(mesg: mesg) else { return }
        let readiness = Self.filteredMetricValue(mesg, fieldNum: 0)
        let level = Self.rawIntValue(mesg, fieldNum: 1)
        guard readiness != nil || level != nil else { return }
        trainingReadinessSamples.append(FitTrainingReadinessSample(
            timestamp: date,
            trainingReadiness: readiness,
            level: level
        ))
    }

    /// `metric_recovery` (global 284): carries no time field of its own, so
    /// the timestamp resolves against the file's running reference. 0 is a
    /// real reading ("fully recovered"), not a sentinel — only negative
    /// values are filtered.
    private func handleMetricRecovery(_ mesg: Mesg) {
        guard let date = resolvedGenericDate(mesg: mesg) else { return }
        guard let minutes = Self.rawIntValue(mesg, fieldNum: 0), minutes >= 0 else { return }
        recoveryTimeSamples.append(FitRecoveryTimeSample(timestamp: date, recoveryMinutes: minutes))
    }

    /// `endurance_score` (global 403).
    private func handleEnduranceScore(_ mesg: Mesg) {
        guard let date = resolvedGenericDate(mesg: mesg) else { return }
        let score = Self.filteredMetricValue(mesg, fieldNum: 0)
        let level = Self.rawIntValue(mesg, fieldNum: 1)
        guard score != nil || level != nil else { return }
        enduranceScoreSamples.append(FitEnduranceScoreSample(
            timestamp: date,
            enduranceScore: score,
            level: level
        ))
    }

    /// `functional_metrics` (global 356).
    private func handleFunctionalMetrics(_ mesg: Mesg) {
        guard let date = resolvedGenericDate(mesg: mesg) else { return }
        let ftp = Self.filteredMetricValue(mesg, fieldNum: 4)
        let runningPower = Self.filteredMetricValue(mesg, fieldNum: 7)
        let runningLthr = Self.filteredMetricValue(mesg, fieldNum: 8)
        let cyclingLthr = Self.filteredMetricValue(mesg, fieldNum: 9)
        guard ftp != nil || runningPower != nil || runningLthr != nil || cyclingLthr != nil else { return }
        functionalMetricsSamples.append(FitFunctionalMetricsSample(
            timestamp: date,
            cyclingLactateThresholdHr: cyclingLthr,
            functionalThresholdPower: ftp,
            runningLactateThresholdHr: runningLthr,
            runningThresholdPower: runningPower
        ))
    }

    /// `load_history` (global 232). File raw status values 0...8 map via
    /// `FitTrainingStatus(rawValue:)`; an unknown raw value maps to nil
    /// instead of leaking through as a raw integer. The paused record
    /// (status absent, field 9 present) is synthesized as `.paused`.
    private func handleLoadHistory(_ mesg: Mesg) {
        guard let date = resolvedGenericDate(mesg: mesg) else { return }
        let pausedQualifier = mesg.getFieldValue(fieldNum: 9) != nil
        let status: FitTrainingStatus?
        if let rawStatus = Self.rawIntValue(mesg, fieldNum: 2) {
            status = FitTrainingStatus(rawValue: rawStatus)
        } else if pausedQualifier {
            status = .paused
        } else {
            return
        }
        // An unknown raw status maps to nil; without the field-9 qualifier
        // that leaves no surviving field, so the record produces no sample.
        if status == nil && !pausedQualifier { return }
        trainingStatusSamples.append(FitTrainingStatusSample(timestamp: date, status: status))
    }

    /// `dive_readiness` (global 418): the timestamp resolves from field 253,
    /// then local_timestamp (field 1), then the file's running reference.
    private func handleDiveReadiness(_ mesg: Mesg) {
        guard let date = resolvedGenericDate(mesg: mesg, timeField: 1) else { return }
        guard let readiness = Self.filteredMetricValue(mesg, fieldNum: 2) else { return }
        diveReadinessSamples.append(FitDiveReadinessSample(timestamp: date, diveReadiness: readiness))
    }

    /// `hr` (global 132) inside a monitoring-family file: the anchor
    /// filtered-bpm reading (field 6, index 0) at the message timestamp.
    /// The full event-timestamp expansion (HrMesgUtil) is internal to the
    /// FIT SDK and out of scope here.
    private func handleHr(_ mesg: Mesg) {
        guard
            let date = resolvedGenericDate(mesg: mesg),
            let bpm = Self.numericFieldValue(mesg, fieldNum: 6),
            let heartRate = UInt8(exactly: bpm) else { return }
        heartRateSamples.append(FitHeartRateSample(timestamp: date, heartRate: heartRate))
    }

    /// `record` (global 20) inside a monitoring-family file: the heart-rate
    /// field (field 3) at the message timestamp. Activity files route to
    /// FitActivityParser, so this capture is scoped to monitoring files.
    private func handleRecord(_ mesg: Mesg) {
        guard
            let date = resolvedGenericDate(mesg: mesg),
            let bpm = Self.numericFieldValue(mesg, fieldNum: 3),
            let heartRate = UInt8(exactly: bpm) else { return }
        heartRateSamples.append(FitHeartRateSample(timestamp: date, heartRate: heartRate))
    }

    /// The generic message's timestamp: field 253, then the message's
    /// designated time field, then the file's running reference. A timestamp
    /// read from the message advances the running reference.
    private func resolvedGenericDate(mesg: Mesg, timeField: UInt8? = nil) -> Date? {
        if let seconds = Self.numericFieldValue(mesg, fieldNum: 253) {
            let date = DateTime(timestamp: seconds).date
            lastMonitoringTimestamp = date
            return date
        }
        if let timeField, let seconds = Self.numericFieldValue(mesg, fieldNum: timeField) {
            let date = DateTime(timestamp: seconds).date
            lastMonitoringTimestamp = date
            return date
        }
        return lastMonitoringTimestamp
    }

    /// A numeric field value as a Double, robust to every numeric base type;
    /// nil when the field is absent.
    private static func numericValue(_ mesg: Mesg, fieldNum: UInt8) -> Double? {
        guard let raw = mesg.getFieldValue(fieldNum: fieldNum) else { return nil }
        if let value = raw as? Double { return value }
        if let value = raw as? Float { return Double(value) }
        if let value = raw as? UInt8 { return Double(value) }
        if let value = raw as? UInt16 { return Double(value) }
        if let value = raw as? UInt32 { return Double(value) }
        if let value = raw as? UInt64 { return Double(value) }
        if let value = raw as? Int8 { return Double(value) }
        if let value = raw as? Int16 { return Double(value) }
        if let value = raw as? Int32 { return Double(value) }
        if let value = raw as? Int64 { return Double(value) }
        if let value = raw as? NSNumber { return value.doubleValue }
        return nil
    }

    /// A metric value under Gadgetbridge's `addMetric` filter: nil when the
    /// field is absent, <= 0, or NaN.
    private static func filteredMetricValue(_ mesg: Mesg, fieldNum: UInt8) -> Int? {
        guard let value = numericValue(mesg, fieldNum: fieldNum) else { return nil }
        if value <= 0 || value.isNaN { return nil }
        return Int(exactly: value)
    }

    /// A numeric field value as an Int, unfiltered; nil when absent or not
    /// exactly representable.
    private static func rawIntValue(_ mesg: Mesg, fieldNum: UInt8) -> Int? {
        guard let value = numericValue(mesg, fieldNum: fieldNum) else { return nil }
        return Int(exactly: value)
    }
}

extension FitMonitoringParser: MaxMetDataMesgListener {
    public func onMesg(_ mesg: MaxMetDataMesg) {
        handleMaxMetData(mesg)
    }
}

extension FitMonitoringParser: MesgListener {
    public func onMesg(_ mesg: Mesg) {
        switch mesg.mesgNum {
        case 402: handleHillScore(mesg)
        case 369: handleTrainingReadiness(mesg)
        case 284: handleMetricRecovery(mesg)
        case 403: handleEnduranceScore(mesg)
        case 356: handleFunctionalMetrics(mesg)
        case 232: handleLoadHistory(mesg)
        case 418: handleDiveReadiness(mesg)
        case 132: handleHr(mesg)
        case 20: handleRecord(mesg)
        default: break
        }
    }
}

extension FitMonitoringParser: MonitoringMesgListener {
    public func onMesg(_ mesg: MonitoringMesg) {
        handleMonitoring(mesg)
    }
}

extension FitMonitoringParser: MonitoringHrDataMesgListener {
    public func onMesg(_ mesg: MonitoringHrDataMesg) {
        handleRestingHeartRate(mesg)
    }
}

extension FitMonitoringParser: MonitoringInfoMesgListener {
    public func onMesg(_ mesg: MonitoringInfoMesg) {
        handleMonitoringInfo(mesg)
    }
}

extension FitMonitoringParser: StressLevelMesgListener {
    public func onMesg(_ mesg: StressLevelMesg) {
        handleStressLevel(mesg)
    }
}

extension FitMonitoringParser: Spo2DataMesgListener {
    public func onMesg(_ mesg: Spo2DataMesg) {
        handleSpo2Data(mesg)
    }
}

extension FitMonitoringParser: RespirationRateMesgListener {
    public func onMesg(_ mesg: RespirationRateMesg) {
        handleRespirationRate(mesg)
    }
}

extension FitMonitoringParser: HrvValueMesgListener {
    public func onMesg(_ mesg: HrvValueMesg) {
        handleHrvValue(mesg)
    }
}

extension FitMonitoringParser: BeatIntervalsMesgListener {
    public func onMesg(_ mesg: BeatIntervalsMesg) {
        handleBeatIntervals(mesg)
    }
}

extension FitMonitoringParser: BatteryMesgListener {
    public func onMesg(_ mesg: BatteryMesg) {
        handleBattery(mesg)
    }
}
