/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios (GNU Affero General Public License
 version 3). */

import FITSwiftSDK
import Foundation
import GarminEntities
import Testing
@testable import GarminCore

@Suite("FIT sleep parser")
struct FitSleepParserTests {
    @Test
    func buildsSessionFromSleepLevelsAndInBedEvents() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg())

        let start = EventMesg()
        try start.setTimestamp(DateTime(timestamp: 3_600))
        try start.setEventType(.start)
        encoder.write(mesg: start)

        for (offset, level) in [(60, SleepLevel.awake), (120, SleepLevel.light), (180, SleepLevel.deep)] as
            [(UInt32, SleepLevel)]
        {
            let sleepLevel = SleepLevelMesg()
            try sleepLevel.setTimestamp(DateTime(timestamp: 3_600 + offset))
            try sleepLevel.setSleepLevel(level)
            encoder.write(mesg: sleepLevel)
        }

        let stop = EventMesg()
        try stop.setTimestamp(DateTime(timestamp: 7_200))
        try stop.setEventType(.stop)
        encoder.write(mesg: stop)

        let parser = FitSleepParser()
        try parser.parse([UInt8](encoder.close()))

        let session = try #require(parser.session)
        #expect(session.inBedStartDate == Self.date(3_600))
        #expect(session.inBedEndDate == Self.date(7_200))
        // Upper-bound semantics: each message ends its span, first span
        // starts at the in-bed start event.
        #expect(session.events.count == 3)
        #expect(session.events[0].stage == .awake)
        #expect(session.events[0].startDate == Self.date(3_600))
        #expect(session.events[0].endDate == Self.date(3_600 + 60))
        #expect(session.events[1].stage == .light)
        #expect(session.events[1].startDate == Self.date(3_600 + 60))
        #expect(session.events[1].endDate == Self.date(3_600 + 120))
        #expect(session.events[2].stage == .deep)
        #expect(session.events[2].startDate == Self.date(3_600 + 120))
        #expect(session.events[2].endDate == Self.date(3_600 + 180))
    }

    @Test
    func trailingStageBlockIsClosedAtWake() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg())

        let start = EventMesg()
        try start.setTimestamp(DateTime(timestamp: 0))
        try start.setEventType(.start)
        encoder.write(mesg: start)

        let sleepLevel = SleepLevelMesg()
        try sleepLevel.setTimestamp(DateTime(timestamp: 60))
        try sleepLevel.setSleepLevel(SleepLevel.rem)
        encoder.write(mesg: sleepLevel)

        let stop = EventMesg()
        try stop.setTimestamp(DateTime(timestamp: 4_000))
        try stop.setEventType(.stop)
        encoder.write(mesg: stop)

        let parser = FitSleepParser()
        try parser.parse([UInt8](encoder.close()))

        let session = try #require(parser.session)
        // Upper-bound semantics: the single REM message ends its span at
        // its own timestamp; the tail after the last message is uncovered.
        #expect(session.events.count == 1)
        #expect(session.events[0].stage == .rem)
        #expect(session.events[0].startDate == Self.date(0))
        #expect(session.events[0].endDate == Self.date(60))
    }

    @Test
    func unmeasurablePeriodClosesThePrecedingStageBlock() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg())

        let start = EventMesg()
        try start.setTimestamp(DateTime(timestamp: 3_600))
        try start.setEventType(.start)
        encoder.write(mesg: start)

        // Light sleep, an unmeasurable stretch, then REM: the light block
        // must survive the unmeasurable period instead of being dropped.
        for (offset, level) in [
            (60, SleepLevel.light),
            (120, SleepLevel.light),
            (180, SleepLevel.unmeasurable),
            (240, SleepLevel.rem),
        ] as [(UInt32, SleepLevel)] {
            let sleepLevel = SleepLevelMesg()
            try sleepLevel.setTimestamp(DateTime(timestamp: 3_600 + offset))
            try sleepLevel.setSleepLevel(level)
            encoder.write(mesg: sleepLevel)
        }

        let stop = EventMesg()
        try stop.setTimestamp(DateTime(timestamp: 7_200))
        try stop.setEventType(.stop)
        encoder.write(mesg: stop)

        let parser = FitSleepParser()
        try parser.parse([UInt8](encoder.close()))

        let session = try #require(parser.session)
        // Upper-bound semantics: each measurable message ends its own
        // span. The unmeasurable message advances the boundary without
        // emitting; that period (3720-3780) stays uncovered, and the REM
        // span starts at the unmeasurable message's timestamp.
        #expect(session.events.count == 3)
        #expect(session.events[0].stage == .light)
        #expect(session.events[0].startDate == Self.date(3_600))
        #expect(session.events[0].endDate == Self.date(3_600 + 60))
        #expect(session.events[1].stage == .light)
        #expect(session.events[1].startDate == Self.date(3_600 + 60))
        #expect(session.events[1].endDate == Self.date(3_600 + 120))
        #expect(session.events[2].stage == .rem)
        #expect(session.events[2].startDate == Self.date(3_600 + 180))
        #expect(session.events[2].endDate == Self.date(3_600 + 240))
    }

    @Test
    func persistsAssessmentSubScores() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg())

        let start = EventMesg()
        try start.setTimestamp(DateTime(timestamp: 3_600))
        try start.setEventType(.start)
        encoder.write(mesg: start)

        let stop = EventMesg()
        try stop.setTimestamp(DateTime(timestamp: 7_200))
        try stop.setEventType(.stop)
        encoder.write(mesg: stop)

        let assessment = SleepAssessmentMesg()
        try assessment.setOverallSleepScore(80)
        try assessment.setDeepSleepScore(70)
        try assessment.setLightSleepScore(60)
        try assessment.setRemSleepScore(50)
        try assessment.setCombinedAwakeScore(40)
        try assessment.setSleepDurationScore(90)
        try assessment.setSleepQualityScore(85)
        try assessment.setSleepRecoveryScore(75)
        encoder.write(mesg: assessment)

        let parser = FitSleepParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.assessments.count == 1)
        let parsed = try #require(parser.assessments.first)
        // The assessment message has no timestamp of its own; it is dated
        // with the end of the in-bed period.
        #expect(parsed.date == Self.date(7_200))
        #expect(parsed.overallScore == 80)
        #expect(parsed.deepScore == 70)
        #expect(parsed.lightScore == 60)
        #expect(parsed.remScore == 50)
        #expect(parsed.awakeScore == 40)
        #expect(parsed.durationScore == 90)
        #expect(parsed.qualityScore == 85)
        #expect(parsed.recoveryScore == 75)
    }

    @Test
    func capturesSleepDisruptions() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg())

        let period = SleepDisruptionSeverityPeriodMesg()
        try period.setTimestamp(DateTime(timestamp: 3_600))
        try period.setSeverity(.medium)
        encoder.write(mesg: period)

        let overnight = SleepDisruptionOvernightSeverityMesg()
        try overnight.setTimestamp(DateTime(timestamp: 7_200))
        try overnight.setSeverity(.high)
        encoder.write(mesg: overnight)

        let parser = FitSleepParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.disruptions.count == 2)
        let parsedPeriod = try #require(parser.disruptions[0])
        #expect(parsedPeriod.date == Self.date(3_600))
        #expect(parsedPeriod.severity == .medium)
        #expect(parsedPeriod.overnight == false)
        let parsedOvernight = try #require(parser.disruptions[1])
        #expect(parsedOvernight.date == Self.date(7_200))
        #expect(parsedOvernight.severity == .high)
        #expect(parsedOvernight.overnight == true)
    }

    @Test
    func sleepFileWithoutSessionHasNoSessionButKeepsOtherData() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg())

        let disruption = SleepDisruptionSeverityPeriodMesg()
        try disruption.setTimestamp(DateTime(timestamp: 3_600))
        try disruption.setSeverity(.low)
        encoder.write(mesg: disruption)

        let parser = FitSleepParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.session == nil)
        #expect(parser.disruptions.count == 1)
    }

    @Test
    func assessmentAppearingBeforeInBedEventsStillGetsADate() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg())

        // The assessment message precedes the in-bed events in the file.
        let assessment = SleepAssessmentMesg()
        try assessment.setOverallSleepScore(80)
        encoder.write(mesg: assessment)

        let start = EventMesg()
        try start.setTimestamp(DateTime(timestamp: 3_600))
        try start.setEventType(.start)
        encoder.write(mesg: start)

        let stop = EventMesg()
        try stop.setTimestamp(DateTime(timestamp: 7_200))
        try stop.setEventType(.stop)
        encoder.write(mesg: stop)

        let parser = FitSleepParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.assessments.count == 1)
        #expect(try #require(parser.assessments.first).date == Self.date(7_200))
    }

    @Test
    func parsesSleepDataFixtureIntoSessionAndAssessments() throws {
        guard let url = Bundle.module.url(
            forResource: "anonymized_SLEEP_DATA",
            withExtension: "fit",
            subdirectory: "Fixtures/sleep"
        ) else {
            Issue.record("fixture not found")
            return
        }
        let data = try Data(contentsOf: url)
        let parser = FitSleepParser()
        try parser.parse([UInt8](data))

        let session = try #require(parser.session)
        #expect(session.inBedStartDate == Self.dateFromIso("2025-05-16T21:52:56Z"))
        #expect(session.inBedEndDate == Self.dateFromIso("2025-05-17T07:18:56Z"))
        #expect(session.events.count == 31)

        #expect(parser.assessments.count == 1)
        let assessment = try #require(parser.assessments.first)
        #expect(assessment.date == Self.dateFromIso("2025-05-17T07:18:56Z"))
        #expect(assessment.overallScore == 58)
        #expect(assessment.deepScore == 75)
        #expect(assessment.lightScore == 77)
        #expect(assessment.remScore == 78)
        #expect(assessment.awakeScore == 20)
        #expect(assessment.durationScore == 100)
        #expect(assessment.qualityScore == 56)
        #expect(assessment.recoveryScore == 63)

        #expect(parser.disruptions.isEmpty)
    }

    @Test
    func parsesSleepDisruptionsFixtureIntoDisruptions() throws {
        guard let url = Bundle.module.url(
            forResource: "anonymized_SLEEP_DISRUPTIONS",
            withExtension: "fit",
            subdirectory: "Fixtures/sleep_disruptions"
        ) else {
            Issue.record("fixture not found")
            return
        }
        let data = try Data(contentsOf: url)
        let parser = FitSleepParser()
        try parser.parse([UInt8](data))

        #expect(parser.session == nil)
        #expect(parser.assessments.isEmpty)
        #expect(parser.disruptions.count == 12)

        let first = try #require(parser.disruptions.first)
        #expect(first.date == Self.dateFromIso("2025-05-17T07:18:56Z"))
        #expect(first.severity == FitSleepDisruptionSeverity.none)
        #expect(first.overnight == true)

        let lowDisruption = parser.disruptions.first { $0.severity == FitSleepDisruptionSeverity.low }
        #expect(lowDisruption != nil)
        #expect(lowDisruption?.date == Self.dateFromIso("2025-05-17T02:49:14Z"))
        #expect(lowDisruption?.overnight == false)
    }

    static func dateFromIso(_ iso: String) -> Date {
        let formatter = ISO8601DateFormatter()
        return formatter.date(from: iso)!
    }

    static func fileIdMesg() throws -> FileIdMesg {
        let fileId = FileIdMesg()
        try fileId.setType(.activity)
        return fileId
    }

    static func date(_ timestamp: UInt32) -> Date {
        Date(timeIntervalSince1970: TimeInterval(timestamp) + 631_065_600)
    }
}
