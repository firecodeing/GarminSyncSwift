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

public final class FitActivityParser {
    public private(set) var sessions: [FitWorkoutSession] = []
    public private(set) var records: [FitActivityRecord] = []
    public private(set) var laps: [FitWorkoutLap] = []
    public private(set) var sports: [Sport] = []
    public private(set) var events: [FitActivityEvent] = []
    public private(set) var timeInZones: [FitTimeInZone] = []
    /// The zone rows seen so far, by message index, so the boundaries end
    /// up ascending by zone number whatever order the file carries.
    private var zoneHighsByIndex: [UInt16: UInt8] = [:]
    private var zonesMaxHeartRate: UInt8?
    private var zonesThresholdHeartRate: UInt8?

    /// The watch's heart-rate zone configuration when the file carries
    /// `zones_target`/`hr_zone` rows; nil otherwise.
    public var hrZoneConfig: FitHrZoneConfig? {
        let highs = zoneHighsByIndex.sorted { $0.key < $1.key }.map(\.value)
        guard zonesMaxHeartRate != nil || zonesThresholdHeartRate != nil || !highs.isEmpty else {
            return nil
        }
        return FitHrZoneConfig(
            maxHeartRate: zonesMaxHeartRate,
            thresholdHeartRate: zonesThresholdHeartRate,
            zoneHighBpm: highs
        )
    }

    public var data: FitActivityData {
        FitActivityData(
            sessions: sessions,
            records: records,
            laps: laps,
            sports: sports.compactMap { FitEnumMapping.map($0) },
            events: events,
            timeInZones: timeInZones,
            hrZoneConfig: hrZoneConfig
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
        broadcaster.addListener(self as ZonesTargetMesgListener)
        broadcaster.addListener(self as HrZoneMesgListener)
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
            sport: FitEnumMapping.map(mesg.getSport()),
            totalDistance: mesg.getTotalDistance(),
            totalElapsedTime: mesg.getTotalElapsedTime(),
            averageHeartRate: mesg.getAvgHeartRate(),
            maxHeartRate: mesg.getMaxHeartRate(),
            totalCalories: mesg.getTotalCalories(),
            subSport: FitEnumMapping.map(mesg.getSubSport()),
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
            event: FitEnumMapping.map(mesg.getEvent()),
            eventType: FitEnumMapping.map(mesg.getEventType())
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

extension FitActivityParser: ZonesTargetMesgListener {
    public func onMesg(_ mesg: ZonesTargetMesg) {
        // 0 is the FIT "unset" default, not a real 0 bpm zone input.
        zonesMaxHeartRate = mesg.getMaxHeartRate().flatMap { $0 == 0 ? nil : $0 }
        zonesThresholdHeartRate = mesg.getThresholdHeartRate().flatMap { $0 == 0 ? nil : $0 }
    }
}

extension FitActivityParser: HrZoneMesgListener {
    public func onMesg(_ mesg: HrZoneMesg) {
        guard let high = mesg.getHighBpm() else { return }
        let index = mesg.getMessageIndex() ?? UInt16(zoneHighsByIndex.count)
        zoneHighsByIndex[index] = high
    }
}
