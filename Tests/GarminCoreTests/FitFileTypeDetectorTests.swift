/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios (GNU Affero General Public License
 version 3). */

import FITSwiftSDK
import Foundation
import Testing
@testable import GarminCore

@Suite("FIT file type detector")
struct FitFileTypeDetectorTests {
    @Test
    func detectsGoldenFixtures() throws {
        let expectations: [(String, String, GarminFileType)] = [
            ("Fixtures/activity", "10000000001_ACTIVITY", .activity),
            ("Fixtures/monitoring", "anonymized_WELLNESS", .monitor),
            ("Fixtures/sleep", "anonymized_SLEEP_DATA", .sleep),
            ("Fixtures/hrv", "anonymized_HRV_STATUS", .hrvStatus),
            ("Fixtures/metrics", "anonymized_METRICS", .metrics),
            ("Fixtures/sleep_disruptions", "anonymized_SLEEP_DISRUPTIONS", .slpDisr),
        ]
        for (subdirectory, name, expected) in expectations {
            guard let url = Bundle.module.url(
                forResource: name,
                withExtension: "fit",
                subdirectory: subdirectory
            ) else {
                Issue.record("fixture not found: \(subdirectory)/\(name)")
                continue
            }
            let data = try Data(contentsOf: url)
            #expect(FitFileTypeDetector.detect([UInt8](data)) == expected)
        }
    }

    @Test
    func detectsDetectedButUnparseableType() throws {
        // A course file is a readable FIT file whose type has no typed
        // parser: detection must still resolve the type so the caller can
        // report it as unsupported instead of offering the manual picker.
        guard let url = Bundle.module.url(
            forResource: "TestGpxImport.course",
            withExtension: "fit",
            subdirectory: "Fixtures"
        ) else {
            Issue.record("fixture not found")
            return
        }
        let data = try Data(contentsOf: url)
        #expect(FitFileTypeDetector.detect([UInt8](data)) == .courses)
    }

    @Test
    func returnsNilForNonFitBytes() {
        #expect(FitFileTypeDetector.detect([0, 1, 2, 3, 4, 5]) == nil)
        #expect(FitFileTypeDetector.analyze([0, 1, 2, 3, 4, 5]) == .notFitFile)
        #expect(FitFileTypeDetector.detect([]) == nil)
    }

    @Test
    func returnsNilForFitDataWithoutReadableFileIdType() throws {
        // A readable FIT file whose file_id message declares no type: the
        // bytes decode, but there is no type to map, so detection is
        // undetectable rather than a hard failure.
        let encoder = Encoder()
        let fileId = FileIdMesg()
        encoder.write(mesg: fileId)
        let data = [UInt8](encoder.close())
        #expect(FitFileTypeDetector.detect(data) == nil)
        #expect(FitFileTypeDetector.analyze(data) == .undetectableType)
    }

    @Test
    func detectsEncodedFileIdType() throws {
        let encoder = Encoder()
        let fileId = FileIdMesg()
        try fileId.setType(.monitoringA)
        encoder.write(mesg: fileId)
        let data = [UInt8](encoder.close())
        #expect(FitFileTypeDetector.detect(data) == .monitorA)
    }
}
