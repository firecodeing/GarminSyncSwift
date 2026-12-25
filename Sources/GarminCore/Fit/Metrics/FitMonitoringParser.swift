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

public final class FitMonitoringParser {
    public private(set) var samples: [FitMonitoringSample] = []
    public private(set) var restingHeartRates: [FitRestingHeartRateSample] = []
    public private(set) var restingMetabolicRates: [FitRestingMetabolicRateSample] = []
    public private(set) var stresses: [FitStressSample] = []
    public private(set) var bodyBatterySamples: [FitBodyBatterySample] = []
    public private(set) var spo2Samples: [FitSpo2Sample] = []
    public private(set) var respirationRateSamples: [FitRespirationRateSample] = []
    public private(set) var hrvSamples: [FitHrvSample] = []
    public private(set) var batterySamples: [FitBatterySample] = []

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
            batterySamples: batterySamples
        )
    }

    private var lastMonitoringTimestamp: Date?

    public init() {}

    public func parse(_ data: [UInt8]) throws {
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
        try decoder.read()
    }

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
        let steps = (try? mesg.getSteps()) ?? nil
        samples.append(FitMonitoringSample(
            date: resolvedDate(mesg: mesg),
            heartRate: mesg.getHeartRate(),
            calories: mesg.getCalories(),
            activeCalories: mesg.getActiveCalories(),
            steps: steps,
            distance: mesg.getDistance(),
            cycles: mesg.getCycles(),
            activeTime: mesg.getActiveTime(),
            ascent: mesg.getAscent(),
            descent: mesg.getDescent(),
            moderateActivityMinutes: mesg.getModerateActivityMinutes(),
            vigorousActivityMinutes: mesg.getVigorousActivityMinutes()
        ))
    }

    private func handleRestingHeartRate(_ mesg: MonitoringHrDataMesg) {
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
        let timestamp = Self.stressTimestamp(mesg)
        if let value = mesg.getStressLevelValue() {
            stresses.append(FitStressSample(timestamp: timestamp, value: value))
        }
        // Field 3 (body energy / body battery) is not typed in the SDK profile,
        // so it is read through the generic field accessor.
        if let level = Self.bodyEnergy(from: mesg) {
            bodyBatterySamples.append(FitBodyBatterySample(timestamp: timestamp, level: level))
        }
    }

    /// The stress message's timestamp: the typed stress-level time field,
    /// falling back to the message's own timestamp field (253) — the
    /// record-header time the decoder resolved — the same fallback
    /// Gadgetbridge's `FitStressLevel.getComputedTimestamp` applies when
    /// the watch omits the dedicated time field. Without both, the
    /// message carries no usable time and is dropped.
    private static func stressTimestamp(_ mesg: StressLevelMesg) -> Date? {
        if let time = mesg.getStressLevelTime()?.date {
            return time
        }
        if let raw = mesg.getFieldValue(fieldNum: 253), let seconds = raw as? UInt32 {
            return DateTime(timestamp: seconds).date
        }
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
            mode: mesg.getMode()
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
