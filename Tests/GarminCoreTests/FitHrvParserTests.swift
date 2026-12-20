/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios (GNU Affero General Public License
 version 3). */

import FITSwiftSDK
import Foundation
import Testing
@testable import GarminCore

@Suite("FIT HRV parser")
struct FitHrvParserTests {
    @Test
    func parsesStatusSummaryHrvValuesAndBeatIntervals() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg())

        let summary = HrvStatusSummaryMesg()
        try summary.setTimestamp(DateTime(timestamp: 3_600))
        try summary.setWeeklyAverage(42.5)
        try summary.setLastNightAverage(38.0)
        try summary.setBaselineLowUpper(50.0)
        try summary.setBaselineBalancedLower(35.0)
        try summary.setBaselineBalancedUpper(45.0)
        encoder.write(mesg: summary)

        let hrvValue = HrvValueMesg()
        try hrvValue.setTimestamp(DateTime(timestamp: 3_600))
        try hrvValue.setValue(41.0)
        encoder.write(mesg: hrvValue)

        let beatIntervals = BeatIntervalsMesg()
        try beatIntervals.setTimestamp(DateTime(timestamp: 3_600))
        try beatIntervals.setTime(index: 0, value: 800)
        try beatIntervals.setTime(index: 1, value: 750)
        encoder.write(mesg: beatIntervals)

        let parser = FitHrvParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.summaries.count == 1)
        let parsedSummary = try #require(parser.summaries.first)
        #expect(parsedSummary.date == Self.date(3_600))
        #expect(parsedSummary.weeklyAverage == 42.5)
        #expect(parsedSummary.lastNightAverage == 38.0)
        #expect(parsedSummary.baselineLowUpper == 50.0)
        #expect(parsedSummary.baselineBalancedLower == 35.0)
        #expect(parsedSummary.baselineBalancedUpper == 45.0)

        // One HRV sample from the value message plus one per beat interval.
        #expect(parser.hrvSamples.count == 3)
        #expect(parser.hrvSamples[0].value == 41.0)
        #expect(parser.hrvSamples[1].value == 800)
        #expect(parser.hrvSamples[2].value == 750)
        #expect(parser.hrvSamples[1].timestamp == Self.date(3_600))
    }

    @Test
    func parsesHrvStatusFixtureIntoSummariesAndSamples() throws {
        guard let url = Bundle.module.url(
            forResource: "anonymized_HRV_STATUS",
            withExtension: "fit",
            subdirectory: "Fixtures/hrv"
        ) else {
            Issue.record("fixture not found")
            return
        }
        let data = try Data(contentsOf: url)
        let parser = FitHrvParser()
        try parser.parse([UInt8](data))

        #expect(!parser.summaries.isEmpty || !parser.hrvSamples.isEmpty)

        for summary in parser.summaries {
            #expect(summary.date != nil)
        }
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
