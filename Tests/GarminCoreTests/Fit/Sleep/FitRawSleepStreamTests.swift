/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, fixture from Gadgetbridge (GNU
 Affero General Public License version 3). */

import FITSwiftSDK
import Foundation
import GarminEntities
import Testing
@testable import GarminCore

@Suite("FIT raw sleep stream")
struct FitRawSleepStreamTests {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    // MARK: - Stream timing (AC18, AC19)

    @Test
    func infoSetsStartAndDefaultStep() {
        let stream = FitRawSleepStream()
        stream.onInfo(timestamp: start, sampleLength: nil)
        stream.onRaw(heartRate: 70, movement: 0)
        stream.onRaw(heartRate: 70, movement: 0)

        let minutes = stream.minutes()
        #expect(minutes.count == 2)
        #expect(minutes[0].time == start)
        #expect(minutes[1].time == start.addingTimeInterval(60))
    }

    @Test
    func infoHonoursSampleLengthWithinRange() {
        let stream = FitRawSleepStream()
        stream.onInfo(timestamp: start, sampleLength: 30)
        stream.onRaw(heartRate: nil, movement: 0)
        stream.onRaw(heartRate: nil, movement: 0)

        let minutes = stream.minutes()
        #expect(minutes[1].time == start.addingTimeInterval(30))
    }

    @Test
    func infoOutsideSampleLengthRangeUsesDefaultStep() {
        for sampleLength in [0, 3_601] {
            let stream = FitRawSleepStream()
            stream.onInfo(timestamp: start, sampleLength: sampleLength)
            stream.onRaw(heartRate: nil, movement: 0)
            stream.onRaw(heartRate: nil, movement: 0)

            let minutes = stream.minutes()
            #expect(minutes[1].time == start.addingTimeInterval(60))
        }
    }

    @Test
    func infoWithoutTimestampIsIgnored() {
        let stream = FitRawSleepStream()
        stream.onInfo(timestamp: nil, sampleLength: 60)
        stream.onRaw(heartRate: 70, movement: 0)

        #expect(stream.rawCount == 1)
        #expect(stream.minutes().isEmpty)
    }

    @Test
    func rawRowsBeforeInfoCountButProduceNoMinuteOrSlotAdvance() {
        let stream = FitRawSleepStream()
        stream.onRaw(heartRate: 70, movement: 0)
        stream.onRaw(heartRate: 70, movement: 0)
        #expect(stream.rawCount == 2)
        #expect(stream.minutes().isEmpty)

        // The info message resets the slot counter: the next raw row takes
        // slot 0, unaffected by the rows that arrived before it.
        stream.onInfo(timestamp: start, sampleLength: 60)
        stream.onRaw(heartRate: 70, movement: 0)
        let minutes = stream.minutes()
        #expect(minutes.count == 1)
        #expect(minutes[0].time == start)
        #expect(stream.rawCount == 3)
    }

    @Test
    func secondInfoMessageResetsTheStream() {
        let stream = FitRawSleepStream()
        stream.onInfo(timestamp: start, sampleLength: 60)
        stream.onRaw(heartRate: 70, movement: 0)
        stream.onInfo(timestamp: start.addingTimeInterval(3_600), sampleLength: 60)
        stream.onRaw(heartRate: 70, movement: 0)

        let minutes = stream.minutes()
        #expect(minutes.count == 2)
        #expect(minutes[1].time == start.addingTimeInterval(3_600))
    }

    @Test
    func levelMessagesAdvanceSlotAndAppendAwakeAndUnmeasurableMinutes() {
        let stream = FitRawSleepStream()
        stream.onInfo(timestamp: start, sampleLength: 60)
        stream.onLevel(timestamp: nil, level: .awake)
        stream.onLevel(timestamp: nil, level: .light)
        stream.onLevel(timestamp: start.addingTimeInterval(7_200), level: .unmeasurable)

        let minutes = stream.minutes()
        #expect(minutes.count == 2)
        #expect(minutes[0].kind == .awake)
        #expect(minutes[0].time == start) // slot time when the message has no timestamp
        #expect(minutes[1].kind == .unmeasurable)
        #expect(minutes[1].time == start.addingTimeInterval(7_200)) // own timestamp wins
    }

    // MARK: - Parser-level raw row decoding (AC18)

    @Test
    func rawRowsDecodeHalfFloatsWithPlausibilityFilters() throws {
        let parser = FitSleepParser()
        let infoTimestamp: UInt32 = 3_600
        // Ten features per row; index 8 is movement, index 9 is heart rate.
        let plausible = FitTestMessageWriter.rawRowBytes([0, 0, 0, 0, 0, 0, 0, 0, 5, 70])
        let slowHeartRate = FitTestMessageWriter.rawRowBytes([0, 0, 0, 0, 0, 0, 0, 0, 0, 10])
        let fastHeartRate = FitTestMessageWriter.rawRowBytes([0, 0, 0, 0, 0, 0, 0, 0, 0, 300])
        let negativeMovement = FitTestMessageWriter.rawRowBytes([0, 0, 0, 0, 0, 0, 0, 0, -5, 70])
        let nanMovement = FitTestMessageWriter.rawRowBytes([0, 0, 0, 0, 0, 0, 0, 0, .nan, 70])
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 273, fields: [
                FitTestMessageWriter.uint16(1, 60), // sample_length
                FitTestMessageWriter.uint32(2, infoTimestamp), // local_timestamp
            ]),
            .init(globalNumber: 274, fields: [FitTestMessageWriter.bytes(0, plausible)]),
            .init(globalNumber: 274, fields: [FitTestMessageWriter.bytes(0, slowHeartRate)]),
            .init(globalNumber: 274, fields: [FitTestMessageWriter.bytes(0, fastHeartRate)]),
            .init(globalNumber: 274, fields: [FitTestMessageWriter.bytes(0, negativeMovement)]),
            .init(globalNumber: 274, fields: [FitTestMessageWriter.bytes(0, nanMovement)]),
        ]))

        #expect(parser.rawMinutes.count == 5)
        let first = try #require(parser.rawMinutes.first)
        #expect(first.kind == .raw)
        #expect(first.heartRate == 70)
        #expect(first.movement == 5)
        #expect(first.time == Self.date(infoTimestamp))
        // Heart rates outside 25...250 bpm are dropped.
        #expect(parser.rawMinutes[1].heartRate == nil)
        #expect(parser.rawMinutes[2].heartRate == nil)
        // Movement is kept only when finite and >= 0; otherwise it is still.
        #expect(parser.rawMinutes[3].movement == 0)
        #expect(parser.rawMinutes[4].movement == 0)
        // Minutes are placed one sample length apart.
        #expect(parser.rawMinutes[1].time == Self.date(infoTimestamp).addingTimeInterval(60))
    }

    @Test
    func malformedRawRowYieldsNoMinute() throws {
        let parser = FitSleepParser()
        try parser.parse(FitTestMessageWriter.fitFile(messages: [
            .init(globalNumber: 273, fields: [
                FitTestMessageWriter.uint16(1, 60),
                FitTestMessageWriter.uint32(2, 3_600),
            ]),
            .init(globalNumber: 274, fields: [FitTestMessageWriter.bytes(0, [UInt8](repeating: 0, count: 10))]),
            .init(globalNumber: 274, fields: [
                FitTestMessageWriter.bytes(0, FitTestMessageWriter.rawRowBytes([0, 0, 0, 0, 0, 0, 0, 0, 0, 70])),
            ]),
        ]))

        #expect(parser.rawMinutes.count == 1)
        #expect(try #require(parser.rawMinutes.first).heartRate == 70)
    }

    private static func date(_ garminSeconds: UInt32) -> Date {
        Date(timeIntervalSince1970: Double(garminSeconds) + 631_065_600)
    }
}
