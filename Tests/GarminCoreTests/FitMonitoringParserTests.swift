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
        entries: [UInt16?]
    ) throws -> [UInt8] {
        let encoder = Encoder()
        encoder.write(mesg: try fileIdMesg())

        if let fullTimestamp {
            let first = MonitoringMesg()
            try first.setTimestamp(DateTime(timestamp: fullTimestamp))
            try first.setHeartRate(60)
            encoder.write(mesg: first)
        }

        for entry in entries {
            let mesg = MonitoringMesg()
            if let timestamp16 = entry {
                try mesg.setTimestamp16(timestamp16)
            }
            encoder.write(mesg: mesg)
        }

        return [UInt8](encoder.close())
    }
}
