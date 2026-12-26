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

public final class FitSleepParser {
    public private(set) var session: FitSleepSession?
    public private(set) var assessments: [FitSleepAssessment] = []
    public private(set) var naps: [FitNap] = []
    public private(set) var disruptions: [FitSleepDisruption] = []
    /// The raw minute stream of a watch that does not stage sleep (#4048).
    public private(set) var rawMinutes: [FitRawSleepMinute] = []
    /// Nights estimated from the raw minute stream; empty when the file
    /// reported real sleep stages.
    public private(set) var estimatedSessions: [FitEstimatedSleepSession] = []
    public private(set) var restlessMoments: [FitSleepRestlessMomentsSample] = []

    public var data: FitSleepData {
        FitSleepData(
            session: session,
            assessments: assessments,
            naps: naps,
            disruptions: disruptions,
            rawMinutes: rawMinutes,
            estimatedSessions: estimatedSessions,
            restlessMoments: restlessMoments
        )
    }

    private var sleepLevelMessages: [(date: Date, level: SleepLevel)] = []
    private var inBedStartDate: Date?
    private var inBedEndDate: Date?
    private var lastSleepLevelDate: Date?
    private var assessmentMessages: [SleepAssessmentMesg] = []
    private let rawStream = FitRawSleepStream()
    /// Whether any `sleep_level` message reported light, deep or rem — the
    /// #4048 fallback trigger stays disarmed while the watch stages sleep.
    private var reportedRealSleepStage = false
    /// The file's running reference timestamp, threaded like the monitoring
    /// parser's `lastMonitoringTimestamp`.
    private var lastSleepTimestamp: Date?

    public init() {}

    public func parse(_ data: [UInt8]) throws {
        let decoder = Decoder(stream: InputStream(data: Data(data)))
        let broadcaster = MesgBroadcaster()
        decoder.addMesgListener(broadcaster)
        broadcaster.addListener(self as SleepLevelMesgListener)
        broadcaster.addListener(self as EventMesgListener)
        broadcaster.addListener(self as SleepAssessmentMesgListener)
        broadcaster.addListener(self as NapEventMesgListener)
        broadcaster.addListener(self as SleepDisruptionSeverityPeriodMesgListener)
        broadcaster.addListener(self as SleepDisruptionOvernightSeverityMesgListener)
        broadcaster.addListener(self as MesgListener)
        try decoder.read()
        buildSession()
        buildAssessments()
        estimateRawSleepIfNeeded()
        rawMinutes = rawStream.minutes()
    }

    /// The #4048 fallback (Gadgetbridge's `processRawSleepSamples`, scoped to
    /// this file): when the file carried raw rows but no real sleep stage,
    /// estimate the night from the raw minute stream.
    private func estimateRawSleepIfNeeded() {
        guard rawStream.rawCount > 0 else { return }
        guard !reportedRealSleepStage else { return }
        estimatedSessions = FitSleepStageEstimator.estimateAll(rawStream.minutes())
    }

    private func buildSession() {
        guard let start = inBedStartDate, let end = inBedEndDate else { return }
        guard !sleepLevelMessages.isEmpty else { return }

        var events: [FitSleepEvent] = []
        // The current stage block: it opens at the FIRST message of the
        // stage and closes at the next message that changes the picture —
        // a different stage, an unmeasurable message, or the wake event.
        // Keeping the block start separate from the previous message
        // date means consecutive same-stage messages extend the block
        // instead of restarting it (the whole block span stays counted).
        var blockStart: Date?
        var blockStage: SleepStage?

        func closeBlock(at date: Date) {
            if let blockStart, let blockStage {
                events.append(FitSleepEvent(startDate: blockStart, endDate: date, stage: blockStage))
            }
        }

        for (date, level) in sleepLevelMessages {
            guard let stage = Self.sleepStage(from: level) else {
                // An unmeasurable message closes the running block here:
                // without this close, the block before the unmeasurable
                // period would be dropped entirely once the next stage
                // opens, silently undercounting the night's stages.
                closeBlock(at: date)
                blockStart = nil
                blockStage = nil
                continue
            }
            if let openStage = blockStage {
                if stage != openStage {
                    closeBlock(at: date)
                    blockStart = date
                    blockStage = stage
                } else if openStage == .awake {
                    // Consecutive awake messages each close their own
                    // block, so awake periods stay message-by-message.
                    closeBlock(at: date)
                    blockStart = date
                }
            } else {
                blockStart = date
                blockStage = stage
            }
        }
        // The final stage block has no successor message to close it: close
        // it at the wake event, so the bedtime-to-wake window is fully
        // covered by the stage events.
        if let blockStart, let blockStage, blockStart < end {
            events.append(FitSleepEvent(startDate: blockStart, endDate: end, stage: blockStage))
        }

        session = FitSleepSession(inBedStartDate: start, inBedEndDate: end, events: events)
    }

    private static func sleepStage(from level: SleepLevel) -> SleepStage? {
        switch level {
        case .awake: return .awake
        case .light: return .light
        case .deep: return .deep
        case .rem: return .rem
        case .unmeasurable, .invalid: return nil
        }
    }

    /// SleepAssessmentMesg carries no timestamp of its own; the assessment is
    /// dated with the end of the in-bed period or the last sleep level. The
    /// dates are resolved after the whole file is parsed because the
    /// assessment message may appear before the in-bed events in the file.
    private func buildAssessments() {
        assessments = assessmentMessages.map { mesg in
            FitSleepAssessment(
                date: inBedEndDate ?? lastSleepLevelDate,
                overallScore: mesg.getOverallSleepScore(),
                deepScore: mesg.getDeepSleepScore(),
                lightScore: mesg.getLightSleepScore(),
                remScore: mesg.getRemSleepScore(),
                awakeScore: mesg.getCombinedAwakeScore(),
                durationScore: mesg.getSleepDurationScore(),
                qualityScore: mesg.getSleepQualityScore(),
                recoveryScore: mesg.getSleepRecoveryScore()
            )
        }
    }

    private func handleNapEvent(_ mesg: NapEventMesg) {
        if let start = mesg.getStartTime()?.date ?? mesg.getTimestamp()?.date {
            lastSleepTimestamp = start
        }
        naps.append(FitNap(
            startDate: mesg.getStartTime()?.date ?? mesg.getTimestamp()?.date,
            endDate: mesg.getEndTime()?.date
        ))
    }

    private func handleSleepDisruptionSeverityPeriod(_ mesg: SleepDisruptionSeverityPeriodMesg) {
        if let date = mesg.getTimestamp()?.date {
            lastSleepTimestamp = date
        }
        disruptions.append(FitSleepDisruption(
            date: mesg.getTimestamp()?.date,
            severity: FitEnumMapping.map(mesg.getSeverity()),
            overnight: false
        ))
    }

    private func handleSleepDisruptionOvernightSeverity(_ mesg: SleepDisruptionOvernightSeverityMesg) {
        if let date = mesg.getTimestamp()?.date {
            lastSleepTimestamp = date
        }
        disruptions.append(FitSleepDisruption(
            date: mesg.getTimestamp()?.date,
            severity: FitEnumMapping.map(mesg.getSeverity()),
            overnight: true
        ))
    }

    // MARK: - Untyped messages (Gadgetbridge #4048 raw sleep, restless moments)

    /// `sleep_data_info` (global 273): sets the raw stream's start and step
    /// when its timestamp resolves; without one the message is ignored. A
    /// second info message resets the stream again.
    private func handleSleepDataInfo(_ mesg: Mesg) {
        guard let date = resolvedTimestamp(mesg: mesg, timeField: 2) else { return }
        rawStream.onInfo(timestamp: date, sampleLength: Self.rawIntValue(mesg, fieldNum: 1))
    }

    /// `sleep_data_raw` (global 274): the row's 20 bytes decode ten
    /// little-endian half-precision floats. A malformed row (byte count != 20)
    /// yields no minute but still counts toward the raw count.
    private func handleSleepDataRaw(_ mesg: Mesg) {
        guard let bytes = Self.rawBytes(mesg, fieldNum: 0), bytes.count == 20 else {
            rawStream.onMalformedRaw()
            return
        }
        let features = (0..<10).map { index in
            let bits = UInt16(bytes[2 * index]) | UInt16(bytes[2 * index + 1]) << 8
            return Self.halfToFloat(bits)
        }
        // Movement is kept when finite and >= 0, heart rate only within
        // 25...250 bpm (Gadgetbridge's `FitSleepDataRaw`).
        let movement = features[8].isFinite && features[8] >= 0 ? features[8] : nil
        let heartRate = (25...250).contains(features[9]) ? features[9] : nil
        rawStream.onRaw(heartRate: heartRate, movement: movement)
    }

    /// `sleep_restless_moments` (global 382): the count is kept whenever
    /// non-nil (0 included). The timestamp resolves from field 253, then
    /// sleep_start (field 0), then the file's running reference.
    private func handleSleepRestlessMoments(_ mesg: Mesg) {
        guard let count = Self.rawIntValue(mesg, fieldNum: 1) else { return }
        guard let date = resolvedTimestamp(mesg: mesg, timeField: 0) else { return }
        restlessMoments.append(FitSleepRestlessMomentsSample(timestamp: date, restlessMomentsCount: count))
    }

    /// The message's timestamp: field 253, then the message's designated time
    /// field, then the file's running reference. A timestamp read from the
    /// message advances the running reference.
    private func resolvedTimestamp(mesg: Mesg, timeField: UInt8? = nil) -> Date? {
        if let seconds = Self.numericFieldValue(mesg, fieldNum: 253) {
            let date = DateTime(timestamp: seconds).date
            lastSleepTimestamp = date
            return date
        }
        if let timeField, let seconds = Self.numericFieldValue(mesg, fieldNum: timeField) {
            let date = DateTime(timestamp: seconds).date
            lastSleepTimestamp = date
            return date
        }
        return lastSleepTimestamp
    }

    /// The FIT-epoch seconds of a numeric field, robust to every base type
    /// the file may declare; nil when the field is absent.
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

    /// A numeric field value as an Int, unfiltered; nil when absent or not
    /// exactly representable.
    private static func rawIntValue(_ mesg: Mesg, fieldNum: UInt8) -> Int? {
        guard let value = numericValue(mesg, fieldNum: fieldNum) else { return nil }
        return Int(exactly: value)
    }

    /// The raw values of a byte-array field, including bytes that equal the
    /// invalid sentinel (0xFF is float data here, not a sentinel — as in
    /// Gadgetbridge's `byteAt`). Nil when the field is absent.
    private static func rawBytes(_ mesg: Mesg, fieldNum: UInt8) -> [UInt8]? {
        guard let field = mesg.getField(fieldNum: fieldNum) else { return nil }
        var bytes: [UInt8] = []
        for index in 0..<256 {
            guard let raw = field.getRawValue(index: index) else { break }
            guard let byte = raw as? UInt8 else { break }
            bytes.append(byte)
        }
        return bytes
    }

    /// IEEE 754 half precision to float (Gadgetbridge's
    /// `FitSleepDataRaw.halfToFloat`).
    private static func halfToFloat(_ bits: UInt16) -> Float {
        let negative = (bits & 0x8000) != 0
        let exponent = UInt32((bits >> 10) & 0x1F)
        let mantissa = UInt32(bits & 0x3FF)
        if exponent == 0 {
            // Zero or subnormal: mantissa * 2^-24
            let value = Float(mantissa) * 5.9604645e-8
            return negative ? -value : value
        }
        if exponent == 0x1F {
            if mantissa != 0 { return .nan }
            return negative ? -Float.infinity : Float.infinity
        }
        // Rebias the exponent from 15 to 127
        let bits32 = UInt32(bits & 0x8000) << 16 | ((exponent + 112) << 23) | (mantissa << 13)
        return Float(bitPattern: bits32)
    }
}

extension FitSleepParser: MesgListener {
    public func onMesg(_ mesg: Mesg) {
        switch mesg.mesgNum {
        case 273: handleSleepDataInfo(mesg)
        case 274: handleSleepDataRaw(mesg)
        case 382: handleSleepRestlessMoments(mesg)
        default: break
        }
    }
}

extension FitSleepParser: SleepLevelMesgListener {
    public func onMesg(_ mesg: SleepLevelMesg) {
        guard let level = mesg.getSleepLevel() else { return }
        let date = mesg.getTimestamp()?.date
        // The raw stream takes every level message (slot advance, and a
        // minute for awake/unmeasurable), with or without a timestamp; the
        // session building below keeps requiring one.
        rawStream.onLevel(timestamp: date, level: level)
        if [.light, .deep, .rem].contains(level) {
            reportedRealSleepStage = true
        }
        guard let date else { return }
        lastSleepLevelDate = date
        lastSleepTimestamp = date
        sleepLevelMessages.append((date, level))
    }
}

extension FitSleepParser: EventMesgListener {
    public func onMesg(_ mesg: EventMesg) {
        guard let timestamp = mesg.getTimestamp() else { return }
        lastSleepTimestamp = timestamp.date
        guard let eventType = mesg.getEventType() else { return }
        switch eventType {
        case .start:
            if inBedStartDate == nil {
                inBedStartDate = timestamp.date
            }
        case .stop:
            inBedEndDate = timestamp.date
        default:
            break
        }
    }
}

extension FitSleepParser: SleepAssessmentMesgListener {
    public func onMesg(_ mesg: SleepAssessmentMesg) {
        assessmentMessages.append(mesg)
    }
}

extension FitSleepParser: NapEventMesgListener {
    public func onMesg(_ mesg: NapEventMesg) {
        handleNapEvent(mesg)
    }
}

extension FitSleepParser: SleepDisruptionSeverityPeriodMesgListener {
    public func onMesg(_ mesg: SleepDisruptionSeverityPeriodMesg) {
        handleSleepDisruptionSeverityPeriod(mesg)
    }
}

extension FitSleepParser: SleepDisruptionOvernightSeverityMesgListener {
    public func onMesg(_ mesg: SleepDisruptionOvernightSeverityMesg) {
        handleSleepDisruptionOvernightSeverity(mesg)
    }
}
