/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, fixture from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import GarminEntities
import Testing
@testable import GarminCore

@Suite("FIT sleep parser raw stream fallback")
struct FitSleepParserRawTests {
    private let infoTimestamp: UInt32 = 3_600

    /// A raw-only sleep file: sleep data info plus enough still raw rows to
    /// hold a qualifying night (window >= 180 min, >= 150 sleep minutes).
    private func rawNightFile(extraMessages: [FitTestMessageWriter.Message] = []) -> [UInt8] {
        var messages: [FitTestMessageWriter.Message] = [
            .init(globalNumber: 273, fields: [
                FitTestMessageWriter.uint16(1, 60), // sample_length
                FitTestMessageWriter.uint32(2, infoTimestamp), // local_timestamp
            ]),
        ]
        let row = FitTestMessageWriter.bytes(
            0,
            FitTestMessageWriter.rawRowBytes([0, 0, 0, 0, 0, 0, 0, 0, 0, 55])
        )
        for _ in 0..<400 {
            messages.append(.init(globalNumber: 274, fields: [row]))
        }
        messages.append(contentsOf: extraMessages)
        return FitTestMessageWriter.fitFile(messages: messages)
    }

    @Test
    func rawOnlyFileYieldsEstimatedSessions() throws {
        let parser = FitSleepParser()
        try parser.parse(rawNightFile())

        #expect(parser.session == nil)
        #expect(parser.rawMinutes.count == 400)
        #expect(parser.estimatedSessions.count == 1)
        let session = try #require(parser.estimatedSessions.first)
        #expect(session.sleepMinutes >= 150)
        // Estimated nights are FitEstimatedSleepSession values, never the
        // watch-reported FitSleepSession (AC22).
        #expect(parser.data.estimatedSessions.count == 1)
        #expect(parser.data.rawMinutes.count == 400)
    }

    @Test
    func fileWithRealStagesSkipsEstimation() throws {
        let parser = FitSleepParser()
        // A sleep_level message reporting light sleep disarms the fallback.
        try parser.parse(rawNightFile(extraMessages: [
            .init(globalNumber: 275, fields: [
                FitTestMessageWriter.uint8(0, 2, baseType: .enumType), // sleep_level = light
                FitTestMessageWriter.uint32(253, infoTimestamp + 400 * 60),
            ]),
        ]))

        #expect(parser.estimatedSessions.isEmpty)
        #expect(parser.rawMinutes.count == 400)
    }

    // MARK: - R10: sleep_restless_moments (global 382)

    @Test
    func restlessMomentsDecodesWithSleepStartTimestamp() throws {
        let parser = FitSleepParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 382, fields: [
                FitTestMessageWriter.uint32(0, 7_200), // sleep_start
                FitTestMessageWriter.uint8(1, 3), // restless_moments_count
            ]),
        ]))

        #expect(parser.restlessMoments.count == 1)
        let sample = try #require(parser.restlessMoments.first)
        #expect(sample.restlessMomentsCount == 3)
        #expect(sample.timestamp == Self.date(7_200))
    }

    @Test
    func restlessMomentsDecodesWithStandardTimestampAndKeepsZero() throws {
        let parser = FitSleepParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 382, fields: [
                FitTestMessageWriter.uint32(253, 7_200),
                FitTestMessageWriter.uint8(1, 0),
            ]),
        ]))

        #expect(parser.restlessMoments.count == 1)
        let sample = try #require(parser.restlessMoments.first)
        #expect(sample.restlessMomentsCount == 0)
        #expect(sample.timestamp == Self.date(7_200))
    }

    @Test
    func restlessMomentsWithoutCountProducesNoSample() throws {
        let parser = FitSleepParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 382, fields: [
                FitTestMessageWriter.uint32(0, 7_200),
            ]),
        ]))

        #expect(parser.restlessMoments.isEmpty)
    }

    @Test
    func restlessMomentsWithoutResolvableTimestampProducesNoSample() throws {
        let parser = FitSleepParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 382, fields: [
                FitTestMessageWriter.uint8(1, 3),
            ]),
        ]))

        #expect(parser.restlessMoments.isEmpty)
    }

    private static func date(_ garminSeconds: UInt32) -> Date {
        Date(timeIntervalSince1970: Double(garminSeconds) + 631_065_600)
    }
}
