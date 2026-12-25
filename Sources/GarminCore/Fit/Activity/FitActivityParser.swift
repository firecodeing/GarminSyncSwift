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

public final class FitActivityParser {
    public private(set) var sessions: [FitWorkoutSession] = []
    public private(set) var records: [FitActivityRecord] = []
    public private(set) var laps: [FitWorkoutLap] = []
    public private(set) var sports: [Sport] = []
    public private(set) var events: [FitActivityEvent] = []
    public private(set) var timeInZones: [FitTimeInZone] = []

    public var data: FitActivityData {
        FitActivityData(
            sessions: sessions,
            records: records,
            laps: laps,
            sports: sports,
            events: events,
            timeInZones: timeInZones
        )
    }

    public init() {}

    public func parse(_ data: [UInt8]) throws {
        let decoder = Decoder(stream: InputStream(data: Data(data)))
        let broadcaster = MesgBroadcaster()
        decoder.addMesgListener(broadcaster)
        broadcaster.addListener(self as RecordMesgListener)
        broadcaster.addListener(self as SessionMesgListener)
        broadcaster.addListener(self as LapMesgListener)
        broadcaster.addListener(self as SportMesgListener)
        broadcaster.addListener(self as EventMesgListener)
        broadcaster.addListener(self as TimeInZoneMesgListener)
        try decoder.read()
    }

    private func handleRecord(_ mesg: RecordMesg) {
        records.append(FitActivityRecord(
            timestamp: mesg.getTimestamp()?.date,
            heartRate: mesg.getHeartRate(),
            cadence: mesg.getCadence(),
            distance: mesg.getDistance(),
            speed: mesg.getSpeed(),
            power: mesg.getPower(),
            altitude: mesg.getAltitude(),
            temperature: mesg.getTemperature(),
            latitude: FitActivityRecord.degrees(fromSemicircles: mesg.getPositionLat()),
            longitude: FitActivityRecord.degrees(fromSemicircles: mesg.getPositionLong())
        ))
    }

    private func handleSession(_ mesg: SessionMesg) {
        sessions.append(FitWorkoutSession(
            startTime: mesg.getStartTime()?.date,
            endTime: mesg.getTimestamp()?.date,
            sport: mesg.getSport(),
            totalDistance: mesg.getTotalDistance(),
            totalElapsedTime: mesg.getTotalElapsedTime(),
            averageHeartRate: mesg.getAvgHeartRate(),
            maxHeartRate: mesg.getMaxHeartRate(),
            totalCalories: mesg.getTotalCalories(),
            subSport: mesg.getSubSport(),
            averageSpeed: mesg.getAvgSpeed(),
            maxSpeed: mesg.getMaxSpeed(),
            averagePower: mesg.getAvgPower(),
            maxPower: mesg.getMaxPower(),
            normalizedPower: mesg.getNormalizedPower(),
            averageCadence: mesg.getAvgCadence(),
            totalAscent: mesg.getTotalAscent(),
            totalDescent: mesg.getTotalDescent(),
            totalTrainingEffect: mesg.getTotalTrainingEffect(),
            trainingStressScore: mesg.getTrainingStressScore(),
            intensityFactor: mesg.getIntensityFactor()
        ))
    }

    private func handleLap(_ mesg: LapMesg) {
        laps.append(FitWorkoutLap(
            startTime: mesg.getStartTime()?.date ?? mesg.getTimestamp()?.date,
            duration: mesg.getTotalElapsedTime(),
            distance: mesg.getTotalDistance(),
            averageHeartRate: mesg.getAvgHeartRate(),
            maxHeartRate: mesg.getMaxHeartRate()
        ))
    }

    private func handleSport(_ mesg: SportMesg) {
        if let sport = mesg.getSport() {
            sports.append(sport)
        }
    }

    private func handleEvent(_ mesg: EventMesg) {
        events.append(FitActivityEvent(
            timestamp: mesg.getTimestamp()?.date,
            event: mesg.getEvent(),
            eventType: mesg.getEventType()
        ))
    }

    private func handleTimeInZone(_ mesg: TimeInZoneMesg) {
        let zones = (0..<Int(mesg.getNumTimeInHrZone())).compactMap { mesg.getTimeInHrZone(index: $0) }
        timeInZones.append(FitTimeInZone(timestamp: mesg.getTimestamp()?.date, timeInHrZone: zones))
    }
}

extension FitActivityParser: RecordMesgListener {
    public func onMesg(_ mesg: RecordMesg) {
        handleRecord(mesg)
    }
}

extension FitActivityParser: SessionMesgListener {
    public func onMesg(_ mesg: SessionMesg) {
        handleSession(mesg)
    }
}

extension FitActivityParser: LapMesgListener {
    public func onMesg(_ mesg: LapMesg) {
        handleLap(mesg)
    }
}

extension FitActivityParser: SportMesgListener {
    public func onMesg(_ mesg: SportMesg) {
        handleSport(mesg)
    }
}

extension FitActivityParser: EventMesgListener {
    public func onMesg(_ mesg: EventMesg) {
        handleEvent(mesg)
    }
}

extension FitActivityParser: TimeInZoneMesgListener {
    public func onMesg(_ mesg: TimeInZoneMesg) {
        handleTimeInZone(mesg)
    }
}
