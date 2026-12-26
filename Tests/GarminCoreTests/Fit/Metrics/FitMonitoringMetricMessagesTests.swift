/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, fixture from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import GarminEntities
import Testing
@testable import GarminCore

@Suite("FIT monitoring parser metric messages")
struct FitMonitoringMetricMessagesTests {
    // MARK: - R2: max_met_data (global 229, typed)

    @Test
    func maxMetDataDecodesScaledVo2MaxAndCategory() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 229, fields: [
                FitTestMessageWriter.uint32(0, 3_600), // update_time
                FitTestMessageWriter.uint16(2, 425), // vo2_max (scale 10)
                FitTestMessageWriter.uint8(8, 1, baseType: .enumType), // max_met_category
            ]),
        ]))

        #expect(parser.vo2MaxSamples.count == 1)
        let sample = try #require(parser.vo2MaxSamples.first)
        #expect(sample.vo2Max == 42.5)
        #expect(sample.category == .cycling)
        #expect(sample.category?.rawValue == 1)
        #expect(sample.timestamp == Self.date(3_600))
    }

    @Test
    func maxMetDataWithZeroVo2MaxProducesNoSample() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 229, fields: [
                FitTestMessageWriter.uint32(0, 3_600),
                FitTestMessageWriter.uint16(2, 0),
            ]),
        ]))

        #expect(parser.vo2MaxSamples.isEmpty)
    }

    @Test
    func maxMetDataWithoutVo2MaxProducesNoSample() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 229, fields: [
                FitTestMessageWriter.uint32(0, 3_600),
                FitTestMessageWriter.uint8(8, 1, baseType: .enumType),
            ]),
        ]))

        #expect(parser.vo2MaxSamples.isEmpty)
    }

    @Test
    func maxMetDataWithUnknownCategoryMapsToNil() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 229, fields: [
                FitTestMessageWriter.uint32(0, 3_600),
                FitTestMessageWriter.uint16(2, 425),
                FitTestMessageWriter.uint8(8, 99, baseType: .enumType),
            ]),
        ]))

        #expect(parser.vo2MaxSamples.count == 1)
        let sample = try #require(parser.vo2MaxSamples.first)
        #expect(sample.vo2Max == 42.5)
        #expect(sample.category == nil)
    }

    // MARK: - R3: hill_score (global 402)

    @Test
    func hillScoreDecodesAllFields() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 402, fields: [
                FitTestMessageWriter.uint8(0, 70), // hill_score
                FitTestMessageWriter.uint8(1, 60), // hill_strength
                FitTestMessageWriter.uint8(2, 50), // hill_endurance
                FitTestMessageWriter.uint8(4, 2, baseType: .enumType), // level
                FitTestMessageWriter.uint32(253, 3_600), // timestamp
            ]),
        ]))

        #expect(parser.hillScores.count == 1)
        let sample = try #require(parser.hillScores.first)
        #expect(sample.hillScore == 70)
        #expect(sample.hillStrength == 60)
        #expect(sample.hillEndurance == 50)
        #expect(sample.level == 2)
        #expect(sample.timestamp == Self.date(3_600))
    }

    @Test
    func hillScoreZeroValueIsNilWhileSiblingsSurvive() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 402, fields: [
                FitTestMessageWriter.uint8(0, 0),
                FitTestMessageWriter.uint8(1, 60),
                FitTestMessageWriter.uint32(253, 3_600),
            ]),
        ]))

        #expect(parser.hillScores.count == 1)
        let sample = try #require(parser.hillScores.first)
        #expect(sample.hillScore == nil)
        #expect(sample.hillStrength == 60)
    }

    // MARK: - R4: training_readiness (global 369)

    @Test
    func trainingReadinessDecodes() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 369, fields: [
                FitTestMessageWriter.uint8(0, 80), // training_readiness
                FitTestMessageWriter.uint8(1, 1, baseType: .enumType), // level
                FitTestMessageWriter.uint32(253, 3_600),
            ]),
        ]))

        #expect(parser.trainingReadinessSamples.count == 1)
        let sample = try #require(parser.trainingReadinessSamples.first)
        #expect(sample.trainingReadiness == 80)
        #expect(sample.level == 1)
        #expect(sample.timestamp == Self.date(3_600))
    }

    // MARK: - R5: metric_recovery (global 284)

    @Test
    func metricRecoveryKeepsZeroReading() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            // Sets the file's running reference timestamp.
            .init(globalNumber: 402, fields: [
                FitTestMessageWriter.uint8(0, 70),
                FitTestMessageWriter.uint32(253, 3_600),
            ]),
            // metric_recovery carries no time field of its own.
            .init(globalNumber: 284, fields: [
                FitTestMessageWriter.uint16(0, 0), // recovery_minutes
            ]),
        ]))

        #expect(parser.recoveryTimeSamples.count == 1)
        let sample = try #require(parser.recoveryTimeSamples.first)
        #expect(sample.recoveryMinutes == 0)
        #expect(sample.timestamp == Self.date(3_600))
    }

    @Test
    func metricRecoveryWithoutMinutesProducesNoSample() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 402, fields: [
                FitTestMessageWriter.uint8(0, 70),
                FitTestMessageWriter.uint32(253, 3_600),
            ]),
            .init(globalNumber: 284, fields: []),
        ]))

        #expect(parser.recoveryTimeSamples.isEmpty)
    }

    // MARK: - R6: endurance_score (global 403)

    @Test
    func enduranceScoreDecodes() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 403, fields: [
                FitTestMessageWriter.uint16(0, 85), // endurance_score
                FitTestMessageWriter.uint8(1, 1, baseType: .enumType), // level
                FitTestMessageWriter.uint32(253, 3_600),
            ]),
        ]))

        #expect(parser.enduranceScoreSamples.count == 1)
        let sample = try #require(parser.enduranceScoreSamples.first)
        #expect(sample.enduranceScore == 85)
        #expect(sample.level == 1)
        #expect(sample.timestamp == Self.date(3_600))
    }

    // MARK: - R7: functional_metrics (global 356)

    @Test
    func functionalMetricsDecodesAllFields() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 356, fields: [
                FitTestMessageWriter.uint16(4, 250), // functional_threshold_power
                FitTestMessageWriter.uint16(7, 240), // running_lactate_threshold_power
                FitTestMessageWriter.uint8(8, 170), // running_lactate_threshold_hr
                FitTestMessageWriter.uint8(9, 165), // cycling_lactate_threshold_hr
                FitTestMessageWriter.uint32(253, 3_600),
            ]),
        ]))

        #expect(parser.functionalMetricsSamples.count == 1)
        let sample = try #require(parser.functionalMetricsSamples.first)
        #expect(sample.functionalThresholdPower == 250)
        #expect(sample.runningThresholdPower == 240)
        #expect(sample.runningLactateThresholdHr == 170)
        #expect(sample.cyclingLactateThresholdHr == 165)
        #expect(sample.timestamp == Self.date(3_600))
    }

    // MARK: - R8: load_history (global 232)

    @Test
    func loadHistoryStatusMapsToTrainingStatusEnum() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 232, fields: [
                FitTestMessageWriter.uint8(2, 7, baseType: .enumType), // training_status
                FitTestMessageWriter.uint32(253, 3_600),
            ]),
        ]))

        #expect(parser.trainingStatusSamples.count == 1)
        let sample = try #require(parser.trainingStatusSamples.first)
        #expect(sample.status == .productive)
        #expect(sample.timestamp == Self.date(3_600))
    }

    @Test
    func loadHistoryNoStatusValueIsKept() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 232, fields: [
                FitTestMessageWriter.uint8(2, 0, baseType: .enumType),
                FitTestMessageWriter.uint32(253, 3_600),
            ]),
        ]))

        #expect(parser.trainingStatusSamples.count == 1)
        #expect(try #require(parser.trainingStatusSamples.first).status == .noStatus)
    }

    @Test
    func loadHistoryPausedRecordSynthesizesPaused() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 232, fields: [
                FitTestMessageWriter.uint8(9, 1), // paused qualifier, status absent
                FitTestMessageWriter.uint32(253, 3_600),
            ]),
        ]))

        #expect(parser.trainingStatusSamples.count == 1)
        #expect(try #require(parser.trainingStatusSamples.first).status == .paused)
    }

    @Test
    func loadHistoryWithoutStatusOrQualifierProducesNoSample() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 232, fields: [
                FitTestMessageWriter.uint32(253, 3_600),
            ]),
        ]))

        #expect(parser.trainingStatusSamples.isEmpty)
    }

    @Test
    func loadHistoryUnknownStatusMapsToNil() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 232, fields: [
                FitTestMessageWriter.uint8(2, 99, baseType: .enumType),
                FitTestMessageWriter.uint32(253, 3_600),
            ]),
        ]))

        // An unknown raw status leaves no surviving field: no sample.
        #expect(parser.trainingStatusSamples.isEmpty)
    }

    @Test
    func loadHistoryUnknownStatusWithQualifierProducesSampleWithNilStatus() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 232, fields: [
                FitTestMessageWriter.uint8(2, 99, baseType: .enumType),
                FitTestMessageWriter.uint8(9, 1),
                FitTestMessageWriter.uint32(253, 3_600),
            ]),
        ]))

        #expect(parser.trainingStatusSamples.count == 1)
        #expect(try #require(parser.trainingStatusSamples.first).status == nil)
    }

    // MARK: - R9: dive_readiness (global 418)

    @Test
    func diveReadinessDecodes() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 418, fields: [
                FitTestMessageWriter.uint8(2, 75), // dive_readiness
                FitTestMessageWriter.uint32(253, 3_600),
            ]),
        ]))

        #expect(parser.diveReadinessSamples.count == 1)
        let sample = try #require(parser.diveReadinessSamples.first)
        #expect(sample.diveReadiness == 75)
        #expect(sample.timestamp == Self.date(3_600))
    }

    // MARK: - R12: validity filtering

    @Test
    func invalidSentinelDecodesAsAbsent() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 402, fields: [
                FitTestMessageWriter.uint8(0, 0xFF), // invalid uint8 sentinel
                FitTestMessageWriter.uint8(1, 60),
                FitTestMessageWriter.uint32(253, 3_600),
            ]),
        ]))

        #expect(parser.hillScores.count == 1)
        let sample = try #require(parser.hillScores.first)
        #expect(sample.hillScore == nil)
        #expect(sample.hillStrength == 60)
    }

    @Test
    func allNilFieldsWithoutTimestampProducesNoSample() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 402, fields: [
                FitTestMessageWriter.uint8(0, 0), // filtered by the <= 0 rule
            ]),
        ]))

        #expect(parser.hillScores.isEmpty)
    }

    // MARK: - D6: enum mapping

    @Test
    func unknownRawSportMapsToNilWithoutDroppingSession() throws {
        let parser = FitActivityParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 18, fields: [
                FitTestMessageWriter.uint8(5, 200, baseType: .enumType), // sport, unknown raw
                FitTestMessageWriter.uint32(253, 3_600),
            ]),
        ]))

        #expect(parser.sessions.count == 1)
        let session = try #require(parser.sessions.first)
        #expect(session.sport == nil)
    }

    private static func date(_ garminSeconds: UInt32) -> Date {
        Date(timeIntervalSince1970: Double(garminSeconds) + 631_065_600)
    }
}
