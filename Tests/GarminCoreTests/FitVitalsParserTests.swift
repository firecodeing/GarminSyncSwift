/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios (GNU Affero General Public License
 version 3). */

import FITSwiftSDK
import Foundation
import Testing
@testable import GarminCore

@Suite("FIT vitals parser")
struct FitVitalsParserTests {
    @Test
    func parsesWeightScaleMessage() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg(.weight))

        let weight = WeightScaleMesg()
        try weight.setTimestamp(DateTime(timestamp: 3_600))
        try weight.setWeight(75.5)
        try weight.setPercentFat(18.0)
        try weight.setBmi(22.5)
        try weight.setMuscleMass(32.0)
        try weight.setBoneMass(3.5)
        encoder.write(mesg: weight)

        let parser = FitVitalsParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.weights.count == 1)
        let parsed = try #require(parser.weights.first)
        #expect(parsed.date == Self.date(3_600))
        #expect(parsed.weight == 75.5)
        #expect(parsed.percentFat == 18.0)
        #expect(parsed.bmi == 22.5)
        #expect(parsed.muscleMass == 32.0)
        #expect(parsed.boneMass == 3.5)
        #expect(parser.bloodPressures.isEmpty)
    }

    @Test
    func parsesBloodPressureMessage() throws {
        let encoder = Encoder()
        encoder.write(mesg: try Self.fileIdMesg(.bloodPressure))

        let bloodPressure = BloodPressureMesg()
        try bloodPressure.setTimestamp(DateTime(timestamp: 3_600))
        try bloodPressure.setSystolicPressure(120)
        try bloodPressure.setDiastolicPressure(80)
        try bloodPressure.setMeanArterialPressure(93)
        try bloodPressure.setHeartRate(60)
        encoder.write(mesg: bloodPressure)

        let parser = FitVitalsParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.bloodPressures.count == 1)
        let parsed = try #require(parser.bloodPressures.first)
        #expect(parsed.date == Self.date(3_600))
        #expect(parsed.systolic == 120)
        #expect(parsed.diastolic == 80)
        #expect(parsed.meanArterialPressure == 93)
        #expect(parsed.heartRate == 60)
        #expect(parser.weights.isEmpty)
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
