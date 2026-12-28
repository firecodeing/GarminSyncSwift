/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, fixture from Gadgetbridge (GNU
 Affero General Public License version 3). */

import FITSwiftSDK
import Foundation
import Testing
@testable import GarminCore

@Suite("FIT monitoring parser")
struct FitMonitoringParserTests {
    @Test
    func gadgetbridgeMessageTypeParsingFixtureDecodesMonitoringMessages() throws {
        guard let url = Bundle.module.url(
            forResource: "TestFitMessageTypeParsing",
            withExtension: "fit",
            subdirectory: "Fixtures"
        ) else {
            Issue.record("fixture not found")
            return
        }
        let data = try Data(contentsOf: url)
        let parser = FitMonitoringParser()
        try parser.parse([UInt8](data))

        #expect(parser.samples.count == 1)
        let sample = try #require(parser.samples.first)
        #expect(sample.date == Date(timeIntervalSince1970: 1_758_499_199))
        #expect(sample.heartRate == 1)
        #expect(sample.calories == 1)
        #expect(sample.distance == 1)
        #expect(sample.cycles == 1)
        #expect(sample.activeTime == 1)
        #expect(sample.ascent == 1)
        #expect(sample.descent == 1)
        #expect(sample.moderateActivityMinutes == 1)
        #expect(sample.vigorousActivityMinutes == 1)

        #expect(parser.restingHeartRates.count == 1)
        let restingHeartRate = try #require(parser.restingHeartRates.first)
        #expect(restingHeartRate.restingHeartRate == 1)
        #expect(restingHeartRate.currentDayRestingHeartRate == 1)

        #expect(parser.restingMetabolicRates.count == 1)
        let metabolicRate = try #require(parser.restingMetabolicRates.first)
        #expect(metabolicRate.restingMetabolicRate == 1)
    }

    @Test
    func timestamp16ComputesFromLastFullTimestamp() throws {
        let parser = FitMonitoringParser()
        try parser.parse(Self.monitoringFixture(
            fullTimestamp: 3_600,
            entries: [3_720]
        ))

        #expect(parser.samples.count == 2)
        let first = try #require(parser.samples.first)
        #expect(first.date == Date(timeIntervalSince1970: 3_600 + 631_065_600))
        let second = try #require(parser.samples.last)
        #expect(second.date == Date(timeIntervalSince1970: 3_720 + 631_065_600))
    }

    @Test
    func timestamp16RolloverAdvancesByWrappedDifference() throws {
        let parser = FitMonitoringParser()
        try parser.parse(Self.monitoringFixture(
            fullTimestamp: 131_072 + 60_000,
            entries: [100]
        ))

        #expect(parser.samples.count == 2)
        let second = try #require(parser.samples.last)
        #expect(second.date == Date(timeIntervalSince1970: 131_072 + 60_000 + 5_636 + 631_065_600))
    }

    @Test
    func monitoringWithoutTimestampInheritsLastTimestamp() throws {
        let parser = FitMonitoringParser()
        try parser.parse(Self.monitoringFixture(
            fullTimestamp: 3_600,
            entries: [nil]
        ))

        #expect(parser.samples.count == 2)
        #expect(parser.samples.compactMap(\.date).count == 2)
        #expect(parser.samples.last?.date == parser.samples.first?.date)
    }

    @Test
    func monitoringWithoutAnyTimestampHasNoDate() throws {
        let parser = FitMonitoringParser()
        try parser.parse(Self.monitoringFixture(fullTimestamp: nil, entries: [nil]))

        #expect(parser.samples.count == 1)
        #expect(parser.samples.first?.date == nil)
    }

    @Test
    func restingHeartRateWithoutValuesIsIgnored() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg())
        encoder.write(mesg: MonitoringHrDataMesg())
        let data = encoder.close()

        let parser = FitMonitoringParser()
        try parser.parse([UInt8](data))

        #expect(parser.restingHeartRates.isEmpty)
    }

    static func fileIdMesg() throws -> FileIdMesg {
        let fileId = FileIdMesg()
        try fileId.setType(.monitoringA)
        return fileId
    }

    static func monitoringFixture(
        fullTimestamp: UInt32?,
        entries: [UInt16?],
        activeCalories: UInt16? = nil
    ) throws -> [UInt8] {
        let encoder = Encoder()
        encoder.write(mesg: try fileIdMesg())

        if let fullTimestamp {
            let first = MonitoringMesg()
            try first.setTimestamp(DateTime(timestamp: fullTimestamp))
            try first.setHeartRate(60)
            if let activeCalories {
                try first.setActiveCalories(activeCalories)
            }
            encoder.write(mesg: first)
        }

        for entry in entries {
            let mesg = MonitoringMesg()
            if let timestamp16 = entry {
                try mesg.setTimestamp16(timestamp16)
            }
            if let activeCalories {
                try mesg.setActiveCalories(activeCalories)
            }
            encoder.write(mesg: mesg)
        }

        return [UInt8](encoder.close())
    }

    @Test
    func monitoringSampleCarriesActiveCalories() throws {
        let parser = FitMonitoringParser()
        try parser.parse(Self.monitoringFixture(
            fullTimestamp: 3_600,
            entries: [3_720],
            activeCalories: 250
        ))

        #expect(parser.samples.count == 2)
        #expect(parser.samples.allSatisfy { $0.activeCalories == 250 })
    }

    @Test
    func monitoringSampleWithoutActiveCaloriesFieldHasNil() throws {
        let parser = FitMonitoringParser()
        try parser.parse(Self.monitoringFixture(
            fullTimestamp: 3_600,
            entries: [3_720]
        ))

        #expect(parser.samples.count == 2)
        #expect(parser.samples.allSatisfy { $0.activeCalories == nil })
    }

    @Test
    func stressLevelPersistsStressAndBodyBatterySamples() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg())

        let stress = StressLevelMesg()
        try stress.setStressLevelValue(25)
        try stress.setStressLevelTime(DateTime(timestamp: 3_600))
        // Field 3 (body energy) is not typed in the SDK profile.
        try stress.setFieldValue(fieldNum: 3, value: UInt8(80))
        encoder.write(mesg: stress)

        let parser = FitMonitoringParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.stresses.count == 1)
        let parsedStress = try #require(parser.stresses.first)
        #expect(parsedStress.timestamp == Self.date(3_600))
        #expect(parsedStress.value == 25)

        #expect(parser.bodyBatterySamples.count == 1)
        let parsedBodyBattery = try #require(parser.bodyBatterySamples.first)
        #expect(parsedBodyBattery.timestamp == Self.date(3_600))
        #expect(parsedBodyBattery.level == 80)
    }

    @Test
    func stressLevelWithoutBodyEnergyProducesNoBodyBatterySample() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg())

        let stress = StressLevelMesg()
        try stress.setStressLevelValue(25)
        try stress.setStressLevelTime(DateTime(timestamp: 3_600))
        encoder.write(mesg: stress)

        let parser = FitMonitoringParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.stresses.count == 1)
        #expect(parser.bodyBatterySamples.isEmpty)
    }

    @Test
    func stressLevelBodyEnergyAcceptsScaledFloatingPointValues() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg())

        let stress = StressLevelMesg()
        try stress.setStressLevelValue(25)
        try stress.setStressLevelTime(DateTime(timestamp: 3_600))
        // A field definition with a scale/offset makes the SDK report the
        // value as a Double; the body energy extraction must accept it.
        try stress.setFieldValue(fieldNum: 3, value: Double(80))
        encoder.write(mesg: stress)

        let parser = FitMonitoringParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.bodyBatterySamples.count == 1)
        let parsedBodyBattery = try #require(parser.bodyBatterySamples.first)
        #expect(parsedBodyBattery.level == 80)
    }

    @Test
    func stressLevelWithoutTimeFieldFallsBackToTheMessageTimestamp() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg())

        let stress = StressLevelMesg()
        try stress.setStressLevelValue(25)
        // No stress-level time field: the message's own timestamp field
        // (253) carries the record time, as on real watches.
        try stress.setFieldValue(fieldNum: 253, value: UInt32(3_600))
        try stress.setFieldValue(fieldNum: 3, value: UInt8(80))
        encoder.write(mesg: stress)

        let parser = FitMonitoringParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.stresses.count == 1)
        let parsedStress = try #require(parser.stresses.first)
        #expect(parsedStress.timestamp == Self.date(3_600))
        #expect(parser.bodyBatterySamples.count == 1)
        let parsedBodyBattery = try #require(parser.bodyBatterySamples.first)
        #expect(parsedBodyBattery.timestamp == Self.date(3_600))
    }

    @Test
    func stressWithoutAnyTimeResolvesAgainstTheRunningReference() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg())

        // A monitoring message at 3_600 sets the running reference.
        let first = MonitoringMesg()
        try first.setTimestamp(DateTime(timestamp: 3_600))
        encoder.write(mesg: first)

        // A stress message without any time field resolves against it.
        let firstStress = StressLevelMesg()
        try firstStress.setStressLevelValue(25)
        encoder.write(mesg: firstStress)

        // A second monitoring message advances the reference; the next
        // stress message resolves against the advanced time — the series
        // keeps distinct, ordered times instead of collapsing to one.
        let second = MonitoringMesg()
        try second.setTimestamp(DateTime(timestamp: 3_600 + 1_800))
        encoder.write(mesg: second)

        let secondStress = StressLevelMesg()
        try secondStress.setStressLevelValue(35)
        encoder.write(mesg: secondStress)

        let parser = FitMonitoringParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.stresses.count == 2)
        #expect(parser.stresses[0].timestamp == Self.date(3_600))
        #expect(parser.stresses[1].timestamp == Self.date(3_600 + 1_800))
    }

    @Test
    func parsesSpo2RespirationHrvAndBatteryMessages() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg())

        let spo2 = Spo2DataMesg()
        try spo2.setTimestamp(DateTime(timestamp: 3_600))
        try spo2.setReadingSpo2(96)
        try spo2.setReadingConfidence(3)
        try spo2.setMode(.continuousCheck)
        encoder.write(mesg: spo2)

        let respiration = RespirationRateMesg()
        try respiration.setTimestamp(DateTime(timestamp: 3_600))
        try respiration.setRespirationRate(14.5)
        encoder.write(mesg: respiration)

        let hrvValue = HrvValueMesg()
        try hrvValue.setTimestamp(DateTime(timestamp: 3_600))
        try hrvValue.setValue(42.0)
        encoder.write(mesg: hrvValue)

        let beatIntervals = BeatIntervalsMesg()
        try beatIntervals.setTimestamp(DateTime(timestamp: 3_600))
        try beatIntervals.setTime(index: 0, value: 800)
        try beatIntervals.setTime(index: 1, value: 750)
        encoder.write(mesg: beatIntervals)

        let battery = BatteryMesg()
        try battery.setTimestamp(DateTime(timestamp: 3_600))
        try battery.setCapacity(85)
        encoder.write(mesg: battery)

        let parser = FitMonitoringParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.spo2Samples.count == 1)
        let parsedSpo2 = try #require(parser.spo2Samples.first)
        #expect(parsedSpo2.timestamp == Self.date(3_600))
        #expect(parsedSpo2.reading == 96)
        #expect(parsedSpo2.confidence == 3)
        #expect(parsedSpo2.mode == .continuousCheck)

        #expect(parser.respirationRateSamples.count == 1)
        #expect(try #require(parser.respirationRateSamples.first).rate == 14.5)

        // One sample from the value message plus one per beat interval.
        #expect(parser.hrvSamples.count == 3)
        #expect(parser.hrvSamples[0].value == 42.0)
        #expect(parser.hrvSamples[1].value == 800)
        #expect(parser.hrvSamples[2].value == 750)

        #expect(parser.batterySamples.count == 1)
        let parsedBattery = try #require(parser.batterySamples.first)
        #expect(parsedBattery.timestamp == Self.date(3_600))
        #expect(parsedBattery.capacity == 85)
    }

    @Test
    func parsesMetricsFixtureWithoutThrowing() throws {
        guard let url = Bundle.module.url(
            forResource: "anonymized_METRICS",
            withExtension: "fit",
            subdirectory: "Fixtures/metrics"
        ) else {
            Issue.record("fixture not found")
            return
        }
        let data = try Data(contentsOf: url)
        let parser = FitMonitoringParser()
        try parser.parse([UInt8](data))

        #expect(parser.samples.isEmpty)
        #expect(parser.restingHeartRates.isEmpty)
        #expect(parser.stresses.isEmpty)
    }

    @Test
    func parsesWellnessFixtureIntoMonitoringSamples() throws {
        guard let url = Bundle.module.url(
            forResource: "anonymized_WELLNESS",
            withExtension: "fit",
            subdirectory: "Fixtures/monitoring"
        ) else {
            Issue.record("fixture not found")
            return
        }
        let data = try Data(contentsOf: url)
        let parser = FitMonitoringParser()
        try parser.parse([UInt8](data))

        #expect(parser.samples.count == 230)
        #expect(parser.restingHeartRates.count == 2)
        #expect(parser.restingMetabolicRates.count == 1)
        #expect(parser.stresses.count == 240)
        #expect(parser.bodyBatterySamples.count == 240)
        #expect(parser.respirationRateSamples.count == 240)

        let firstSample = try #require(parser.samples.first)
        #expect(firstSample.date == Self.dateFromIso("2025-05-17T09:06:00Z"))

        let firstRestingHR = try #require(parser.restingHeartRates.first)
        #expect(firstRestingHR.date == Self.dateFromIso("2025-05-17T09:06:00Z"))
        #expect(firstRestingHR.restingHeartRate == 52)
        #expect(firstRestingHR.currentDayRestingHeartRate == 53)

        let firstStress = try #require(parser.stresses.first)
        #expect(firstStress.timestamp == Self.dateFromIso("2025-05-17T09:07:00Z"))

        let firstBodyBattery = try #require(parser.bodyBatterySamples.first)
        #expect(firstBodyBattery.timestamp == Self.dateFromIso("2025-05-17T09:07:00Z"))
        #expect(firstBodyBattery.level == 69)
    }

    // MARK: - Steps from the main cycles field

    @Test
    func stepsFromCyclesWithoutActivityType() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 55, fields: [
                FitTestMessageWriter.uint32(253, 3_600), // timestamp
                FitTestMessageWriter.uint32(3, 300), // cycles (profile scale 2)
            ]),
        ]))

        #expect(parser.samples.count == 1)
        let sample = try #require(parser.samples.first)
        #expect(sample.steps == 300)
        #expect(sample.cycles == 150.0)
    }

    @Test
    func stepsAgreeWithActivityType() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 55, fields: [
                FitTestMessageWriter.uint32(253, 3_600), // timestamp
                FitTestMessageWriter.uint32(3, 300), // cycles (profile scale 2)
                FitTestMessageWriter.uint8(5, 1, baseType: .enumType), // activityType: running
            ]),
        ]))

        #expect(parser.samples.count == 1)
        let sample = try #require(parser.samples.first)
        // The subfield gate passes here; both derivations read the same
        // raw value.
        #expect(sample.steps == 300)
        #expect(sample.cycles == 150.0)
        #expect(sample.activityType == 1)
    }

    // MARK: - Activity bucket capture

    @Test
    func monitoringSampleCapturesActivityTypeBucket() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 55, fields: [
                FitTestMessageWriter.uint32(253, 3_600), // timestamp
                FitTestMessageWriter.uint8(5, 6, baseType: .enumType), // activityType
            ]),
        ]))

        #expect(parser.samples.count == 1)
        #expect(try #require(parser.samples.first).activityType == 6)
    }

    @Test
    func monitoringSampleDerivesBucketFromCurrentActivityTypeIntensity() throws {
        // Field 24 (currentActivityTypeIntensity, base type BYTE which the
        // SDK decodes as UInt8): the activity type in the low 5 bits, the
        // intensity in the high 3 — 0x21 yields bucket 1.
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 55, fields: [
                FitTestMessageWriter.uint32(253, 3_600), // timestamp
                FitTestMessageWriter.uint8(24, 0x21, baseType: .byte),
            ]),
        ]))

        #expect(parser.samples.count == 1)
        #expect(try #require(parser.samples.first).activityType == 1)
    }

    @Test
    func monitoringSampleWithoutActivityTypeFieldsHasNilBucket() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 55, fields: [
                FitTestMessageWriter.uint32(253, 3_600), // timestamp
                FitTestMessageWriter.uint32(3, 300), // cycles
            ]),
        ]))

        #expect(parser.samples.count == 1)
        #expect(try #require(parser.samples.first).activityType == nil)
    }

    @Test
    func activityTypeFieldWinsOverCurrentActivityTypeIntensity() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 55, fields: [
                FitTestMessageWriter.uint32(253, 3_600), // timestamp
                FitTestMessageWriter.uint8(5, 6, baseType: .enumType), // activityType
                FitTestMessageWriter.uint8(24, 0x21, baseType: .byte), // intensity bucket 1
            ]),
        ]))

        #expect(try #require(parser.samples.first).activityType == 6)
    }

    @Test
    func wellnessFixtureKeepsSameTimestampMultiBucketRecordsRaw() throws {
        guard let url = Bundle.module.url(
            forResource: "anonymized_WELLNESS",
            withExtension: "fit",
            subdirectory: "Fixtures/monitoring"
        ) else {
            Issue.record("fixture not found")
            return
        }
        let data = try Data(contentsOf: url)
        let parser = FitMonitoringParser()
        try parser.parse([UInt8](data))

        // Raw per-record emission is preserved: one sample per record,
        // including the six records the watch wrote at 13:06.
        let at1306 = parser.samples.filter {
            $0.date == Self.dateFromIso("2025-05-17T13:06:00Z")
        }
        #expect(at1306.count == 6)
        // The three step-carrying records are DISTINCT activity buckets
        // (0 = zero-cycle, 6 = the day's main counter, 1 = a second
        // activity); no parse-time merge collapses them.
        let stepRecords = at1306.compactMap { sample -> (Int?, UInt32)? in
            guard let steps = sample.steps else { return nil }
            return (sample.activityType, steps)
        }
        #expect(stepRecords.count == 3)
        #expect(Set(stepRecords.map { $0.0 }).count == 3)
        #expect(stepRecords.map { $0.1 }.sorted() == [0, 101, 2729])
        #expect(stepRecords.contains { $0.0 == 6 && $0.1 == 2729 })
        #expect(stepRecords.contains { $0.0 == 1 && $0.1 == 101 })
        // Zero-cycle records are present raw (bucket 0, cycles 0).
        #expect(
            parser.samples.contains {
                $0.activityType == 0 && $0.cycles == 0 && $0.steps == 0
            }
        )
    }

    // MARK: - Heart rate from hr/record messages in monitoring files

    @Test
    func hrAndRecordMessagesCaptured() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 0, fields: [
                FitTestMessageWriter.uint8(0, 10, baseType: .enumType), // file type: totals
            ]),
            .init(globalNumber: 132, fields: [
                FitTestMessageWriter.uint32(253, 3_600), // timestamp
                FitTestMessageWriter.uint8(6, 91), // filtered_bpm
            ]),
            .init(globalNumber: 20, fields: [
                FitTestMessageWriter.uint32(253, 3_660), // timestamp
                FitTestMessageWriter.uint8(3, 95), // heart_rate
            ]),
            .init(globalNumber: 55, fields: [
                FitTestMessageWriter.uint32(253, 3_600), // timestamp
            ]),
        ]))

        #expect(parser.heartRateSamples.count == 2)
        let hr = try #require(parser.heartRateSamples.first)
        #expect(hr.timestamp == Self.date(3_600))
        #expect(hr.heartRate == 91)
        let record = try #require(parser.heartRateSamples.last)
        #expect(record.timestamp == Self.date(3_660))
        #expect(record.heartRate == 95)
        // The hr/record messages do not add monitoring samples.
        #expect(parser.samples.count == 1)
    }

    @Test
    func hrMessageWithoutTimestampInheritsRunningReference() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 55, fields: [
                FitTestMessageWriter.uint32(253, 3_600), // sets the running reference
            ]),
            .init(globalNumber: 132, fields: [
                FitTestMessageWriter.uint8(6, 91), // no timestamp of its own
            ]),
        ]))

        #expect(parser.heartRateSamples.count == 1)
        let sample = try #require(parser.heartRateSamples.first)
        #expect(sample.timestamp == Self.date(3_600))
        #expect(sample.heartRate == 91)
    }

    @Test
    func hrMessageWithoutAnyTimestampProducesNoEntry() throws {
        let parser = FitMonitoringParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 132, fields: [
                FitTestMessageWriter.uint8(6, 91), // no timestamp anywhere in the file
            ]),
        ]))

        #expect(parser.heartRateSamples.isEmpty)
    }

    static func dateFromIso(_ iso: String) -> Date {
        let formatter = ISO8601DateFormatter()
        return formatter.date(from: iso)!
    }

    static func date(_ timestamp: UInt32) -> Date {
        Date(timeIntervalSince1970: TimeInterval(timestamp) + 631_065_600)
    }
}
