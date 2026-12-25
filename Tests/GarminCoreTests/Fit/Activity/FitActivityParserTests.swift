/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios (GNU Affero General Public License
 version 3). */

import FITSwiftSDK
import Foundation
import Testing
@testable import GarminCore

@Suite("FIT activity parser")
struct FitActivityParserTests {
    @Test
    func parsesSessionRecordsAndLapsIntoActivityData() throws {
        let startTimestamp: UInt32 = 3_600
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg(.activity))

        let sport = SportMesg()
        try sport.setSport(.running)
        encoder.write(mesg: sport)

        let lap = LapMesg()
        try lap.setStartTime(DateTime(timestamp: startTimestamp))
        try lap.setTimestamp(DateTime(timestamp: startTimestamp + 1_800))
        try lap.setTotalElapsedTime(1_800)
        try lap.setTotalDistance(5_000)
        try lap.setAvgHeartRate(150)
        try lap.setMaxHeartRate(170)
        encoder.write(mesg: lap)

        let record = RecordMesg()
        try record.setTimestamp(DateTime(timestamp: startTimestamp + 60))
        try record.setHeartRate(150)
        try record.setCadence(80)
        try record.setDistance(100)
        try record.setSpeed(2.5)
        try record.setPower(200)
        try record.setAltitude(120)
        try record.setTemperature(20)
        try record.setPositionLat(123_456_789)
        try record.setPositionLong(-123_456_789)
        encoder.write(mesg: record)

        let session = SessionMesg()
        try session.setStartTime(DateTime(timestamp: startTimestamp))
        try session.setTimestamp(DateTime(timestamp: startTimestamp + 1_800))
        try session.setSport(.running)
        try session.setTotalDistance(5_000)
        try session.setTotalElapsedTime(1_800)
        try session.setAvgHeartRate(150)
        try session.setMaxHeartRate(170)
        try session.setTotalCalories(400)
        encoder.write(mesg: session)

        let parser = FitActivityParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.sports == [.running])

        #expect(parser.sessions.count == 1)
        let parsedSession = try #require(parser.sessions.first)
        #expect(parsedSession.startTime == Self.date(startTimestamp))
        #expect(parsedSession.endTime == Self.date(startTimestamp + 1_800))
        #expect(parsedSession.sport == .running)
        #expect(parsedSession.sportName == "running")
        #expect(parsedSession.totalDistance == 5_000)
        #expect(parsedSession.totalElapsedTime == 1_800)
        #expect(parsedSession.averageHeartRate == 150)
        #expect(parsedSession.maxHeartRate == 170)
        #expect(parsedSession.totalCalories == 400)

        #expect(parser.records.count == 1)
        let parsedRecord = try #require(parser.records.first)
        #expect(parsedRecord.timestamp == Self.date(startTimestamp + 60))
        #expect(parsedRecord.heartRate == 150)
        #expect(parsedRecord.cadence == 80)
        #expect(parsedRecord.distance == 100)
        #expect(parsedRecord.speed == 2.5)
        #expect(parsedRecord.power == 200)
        #expect(parsedRecord.altitude == 120)
        #expect(parsedRecord.temperature == 20)
        #expect(parsedRecord.latitude == 123_456_789 * (180.0 / 2_147_483_648.0))
        #expect(parsedRecord.longitude == -123_456_789 * (180.0 / 2_147_483_648.0))

        #expect(parser.laps.count == 1)
        let parsedLap = try #require(parser.laps.first)
        #expect(parsedLap.startTime == Self.date(startTimestamp))
        #expect(parsedLap.duration == 1_800)
        #expect(parsedLap.distance == 5_000)
        #expect(parsedLap.averageHeartRate == 150)
        #expect(parsedLap.maxHeartRate == 170)
    }

    @Test
    func producesOneSessionPerSessionMessage() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg(.activity))
        for timestamp in [3_600, 7_200] as [UInt32] {
            let session = SessionMesg()
            try session.setStartTime(DateTime(timestamp: timestamp))
            try session.setTimestamp(DateTime(timestamp: timestamp + 600))
            try session.setSport(.running)
            encoder.write(mesg: session)
        }

        let parser = FitActivityParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.sessions.count == 2)
        #expect(parser.sessions[0].startTime == Self.date(3_600))
        #expect(parser.sessions[1].startTime == Self.date(7_200))
    }

    @Test
    func capturesEnrichedSessionSummaryFields() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg(.activity))

        let session = SessionMesg()
        try session.setStartTime(DateTime(timestamp: 3_600))
        try session.setTimestamp(DateTime(timestamp: 5_400))
        try session.setSport(.running)
        try session.setSubSport(.street)
        try session.setAvgSpeed(3.0)
        try session.setMaxSpeed(5.5)
        try session.setAvgPower(210)
        try session.setMaxPower(340)
        try session.setNormalizedPower(230)
        try session.setAvgCadence(88)
        try session.setTotalAscent(320)
        try session.setTotalDescent(300)
        try session.setTotalTrainingEffect(3.2)
        try session.setTrainingStressScore(68.5)
        try session.setIntensityFactor(0.92)
        encoder.write(mesg: session)

        let parser = FitActivityParser()
        try parser.parse([UInt8](encoder.close()))

        let parsed = try #require(parser.sessions.first)
        #expect(parsed.subSport == .street)
        #expect(parsed.averageSpeed == 3.0)
        #expect(parsed.maxSpeed == 5.5)
        #expect(parsed.averagePower == 210)
        #expect(parsed.maxPower == 340)
        #expect(parsed.normalizedPower == 230)
        #expect(parsed.averageCadence == 88)
        #expect(parsed.totalAscent == 320)
        #expect(parsed.totalDescent == 300)
        #expect(parsed.totalTrainingEffect == 3.2)
        #expect(parsed.trainingStressScore == 68.5)
        #expect(parsed.intensityFactor == 0.92)
    }

    @Test
    func capturesEventsAndTimeInZone() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg(.activity))

        let event = EventMesg()
        try event.setTimestamp(DateTime(timestamp: 3_600))
        try event.setEvent(.timer)
        try event.setEventType(.start)
        encoder.write(mesg: event)

        let timeInZone = TimeInZoneMesg()
        try timeInZone.setTimestamp(DateTime(timestamp: 3_600))
        try timeInZone.setTimeInHrZone(index: 0, value: 60)
        try timeInZone.setTimeInHrZone(index: 1, value: 120)
        encoder.write(mesg: timeInZone)

        let parser = FitActivityParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.events.count == 1)
        let parsedEvent = try #require(parser.events.first)
        #expect(parsedEvent.timestamp == Self.date(3_600))
        #expect(parsedEvent.event == .timer)
        #expect(parsedEvent.eventType == .start)

        #expect(parser.timeInZones.count == 1)
        let parsedZone = try #require(parser.timeInZones.first)
        #expect(parsedZone.timestamp == Self.date(3_600))
        #expect(parsedZone.timeInHrZone == [60, 120])
    }

    @Test
    func lapFallsBackToMessageTimestampWhenStartTimeIsMissing() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg(.activity))

        let lap = LapMesg()
        try lap.setTimestamp(DateTime(timestamp: 3_600))
        encoder.write(mesg: lap)

        let parser = FitActivityParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.laps.count == 1)
        #expect(try #require(parser.laps.first).startTime == Self.date(3_600))
    }

    @Test
    func parsesDeveloperFieldFixtureRecords() throws {
        guard let url = Bundle.module.url(
            forResource: "TestFitFileDevelopersField",
            withExtension: "fit",
            subdirectory: "Fixtures"
        ) else {
            Issue.record("fixture not found")
            return
        }
        let data = try Data(contentsOf: url)
        let parser = FitActivityParser()
        try parser.parse([UInt8](data))

        #expect(parser.records.count == 3)
        let records = parser.records
        #expect(records[0].heartRate == 140)
        #expect(records[0].cadence == 88)
        #expect(records[0].distance == 510)
        #expect(records[1].heartRate == 143)
        #expect(records[1].cadence == 90)
        #expect(records[1].distance == 2_080)
        #expect(records[2].heartRate == 144)
        #expect(records[2].cadence == 92)
        #expect(records[2].distance == 3_710)
    }

    @Test
    func parsesCourseFixturesIntoRecordsLapsAndEvents() throws {
        for name in ["TestGpxImport.course", "gpx-parser-test-multiple-segments.course"] {
            guard let url = Bundle.module.url(
                forResource: name,
                withExtension: "fit",
                subdirectory: "Fixtures"
            ) else {
                Issue.record("fixture not found: \(name)")
                continue
            }
            let data = try Data(contentsOf: url)
            let parser = FitActivityParser()
            try parser.parse([UInt8](data))

            #expect(parser.records.count == 4)
            for record in parser.records {
                #expect(record.latitude != nil)
                #expect(record.longitude != nil)
            }
            #expect(parser.laps.count == 1)
            #expect(parser.events.count == 2)
            #expect(parser.sessions.isEmpty)
        }
    }

    @Test
    func capturesHrZoneConfigSortedByZoneIndex() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg(.activity))

        let zonesTarget = ZonesTargetMesg()
        try zonesTarget.setMaxHeartRate(190)
        try zonesTarget.setThresholdHeartRate(172)
        encoder.write(mesg: zonesTarget)
        // Zone rows written out of order: the boundaries must still come
        // back ascending by message index.
        for (index, high) in [(UInt16(3), UInt8(153)), (0, 115), (4, 190), (1, 134), (2, 144)] {
            let zone = HrZoneMesg()
            try zone.setMessageIndex(index)
            try zone.setHighBpm(high)
            encoder.write(mesg: zone)
        }

        let parser = FitActivityParser()
        try parser.parse([UInt8](encoder.close()))

        let config = try #require(parser.hrZoneConfig)
        #expect(config.maxHeartRate == 190)
        #expect(config.thresholdHeartRate == 172)
        #expect(config.zoneHighBpm == [115, 134, 144, 153, 190])
        #expect(parser.data.hrZoneConfig == config)
    }

    @Test
    func zeroZoneValuesAreTreatedAsUnset() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg(.activity))

        let zonesTarget = ZonesTargetMesg()
        try zonesTarget.setMaxHeartRate(0)
        try zonesTarget.setThresholdHeartRate(0)
        encoder.write(mesg: zonesTarget)

        let parser = FitActivityParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.hrZoneConfig == nil)
    }

    @Test
    func parsesActivityFixtureIntoSessionsRecordsAndLaps() throws {
        guard let url = Bundle.module.url(
            forResource: "10000000001_ACTIVITY",
            withExtension: "fit",
            subdirectory: "Fixtures/activity"
        ) else {
            Issue.record("fixture not found")
            return
        }
        let data = try Data(contentsOf: url)
        let parser = FitActivityParser()
        try parser.parse([UInt8](data))

        #expect(parser.sessions.count == 5)
        #expect(parser.records.count == 3_683)
        #expect(parser.laps.count == 25)
        #expect(parser.sports.count == 5)
        #expect(parser.events.count == 6)
        #expect(parser.timeInZones.count == 41)
        // The fixture's zones_target carries only unset (0) values, so
        // no zone configuration is reported from it.
        #expect(parser.hrZoneConfig == nil)

        let firstSession = try #require(parser.sessions.first)
        #expect(firstSession.startTime == Self.dateFromIso("2024-11-28T05:09:21Z"))
        #expect(firstSession.sport == .swimming)
        #expect(firstSession.totalDistance == 800.0)
        #expect(firstSession.averageHeartRate == 139)
        #expect(firstSession.maxHeartRate == 163)

        let firstRecord = try #require(parser.records.first)
        #expect(firstRecord.timestamp == Self.dateFromIso("2024-11-28T05:09:22Z"))
        #expect(firstRecord.heartRate == 91)

        let firstLap = try #require(parser.laps.first)
        #expect(firstLap.startTime == Self.dateFromIso("2024-11-28T05:09:21Z"))
    }

    static func dateFromIso(_ iso: String) -> Date {
        let formatter = ISO8601DateFormatter()
        return formatter.date(from: iso)!
    }

    static func fileIdMesg(_ type: File) throws -> FileIdMesg {
        let fileId = FileIdMesg()
        try fileId.setType(type)
        return fileId
    }

    static func date(_ timestamp: UInt32) -> Date {
        Date(timeIntervalSince1970: TimeInterval(timestamp) + 631_065_600)
    }
}
