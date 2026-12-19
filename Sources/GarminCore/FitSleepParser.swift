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

    private var sleepLevelMessages: [(date: Date, level: SleepLevel)] = []
    private var inBedStartDate: Date?
    private var inBedEndDate: Date?

    public init() {}

    public func parse(_ data: [UInt8]) throws {
        let decoder = Decoder(stream: InputStream(data: Data(data)))
        let broadcaster = MesgBroadcaster()
        decoder.addMesgListener(broadcaster)
        broadcaster.addListener(self as SleepLevelMesgListener)
        broadcaster.addListener(self as EventMesgListener)
        try decoder.read()
        buildSession()
    }

    private func buildSession() {
        guard let start = inBedStartDate, let end = inBedEndDate else { return }
        guard !sleepLevelMessages.isEmpty else { return }

        var events: [FitSleepEvent] = []
        var lastDate: Date?
        var lastStage: SleepStage?

        for (date, level) in sleepLevelMessages {
            guard let stage = Self.sleepStage(from: level) else {
                lastDate = date
                lastStage = nil
                continue
            }
            if let lastDate, let lastStage, stage != lastStage || lastStage == .awake {
                events.append(FitSleepEvent(startDate: lastDate, endDate: date, stage: lastStage))
            }
            lastDate = date
            lastStage = stage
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
}

extension FitSleepParser: SleepLevelMesgListener {
    public func onMesg(_ mesg: SleepLevelMesg) {
        guard let timestamp = mesg.getTimestamp(), let level = mesg.getSleepLevel() else { return }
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
