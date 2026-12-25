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

public final class FitSleepParser {
    public private(set) var session: FitSleepSession?
    public private(set) var assessments: [FitSleepAssessment] = []
    public private(set) var naps: [FitNap] = []
    public private(set) var disruptions: [FitSleepDisruption] = []

    public var data: FitSleepData {
        FitSleepData(session: session, assessments: assessments, naps: naps, disruptions: disruptions)
    }

    private var sleepLevelMessages: [(date: Date, level: SleepLevel)] = []
    private var inBedStartDate: Date?
    private var inBedEndDate: Date?
    private var lastSleepLevelDate: Date?
    private var assessmentMessages: [SleepAssessmentMesg] = []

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
        try decoder.read()
        buildSession()
        buildAssessments()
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
        naps.append(FitNap(
            startDate: mesg.getStartTime()?.date ?? mesg.getTimestamp()?.date,
            endDate: mesg.getEndTime()?.date
        ))
    }

    private func handleSleepDisruptionSeverityPeriod(_ mesg: SleepDisruptionSeverityPeriodMesg) {
        disruptions.append(FitSleepDisruption(
            date: mesg.getTimestamp()?.date,
            severity: mesg.getSeverity(),
            overnight: false
        ))
    }

    private func handleSleepDisruptionOvernightSeverity(_ mesg: SleepDisruptionOvernightSeverityMesg) {
        disruptions.append(FitSleepDisruption(
            date: mesg.getTimestamp()?.date,
            severity: mesg.getSeverity(),
            overnight: true
        ))
    }
}

extension FitSleepParser: SleepLevelMesgListener {
    public func onMesg(_ mesg: SleepLevelMesg) {
        guard let timestamp = mesg.getTimestamp(), let level = mesg.getSleepLevel() else { return }
        lastSleepLevelDate = timestamp.date
        sleepLevelMessages.append((timestamp.date, level))
    }
}

extension FitSleepParser: EventMesgListener {
    public func onMesg(_ mesg: EventMesg) {
        guard let timestamp = mesg.getTimestamp() else { return }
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
