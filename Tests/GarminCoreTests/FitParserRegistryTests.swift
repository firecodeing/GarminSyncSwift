/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios (GNU Affero General Public License
 version 3). */

import FITSwiftSDK
import Foundation
import Testing
@testable import GarminCore

@Suite("FIT parser registry")
struct FitParserRegistryTests {
    @Test
    func routesActivityFilesToTheActivityParser() throws {
        let result = try FitParserRegistry.parse(Self.emptyActivityFile(), fileType: .activity)
        guard let result, case .activity(let data) = result else {
            Issue.record("expected activity result")
            return
        }
        #expect(data.sessions.isEmpty)
    }

    @Test
    func routesMonitoringFileTypesToTheMonitoringParser() throws {
        for fileType in [GarminFileType.monitor, .monitorA, .monitorDaily, .metrics, .device58, .summary, .totals] {
            let result = try FitParserRegistry.parse(Self.emptyMonitoringFile(), fileType: fileType)
            guard let result, case .monitoring = result else {
                Issue.record("expected monitoring result for \(fileType)")
                continue
            }
        }
    }

    @Test
    func routesSleepFileTypesToTheSleepParser() throws {
        for fileType in [GarminFileType.sleep, .slpDisr] {
            let result = try FitParserRegistry.parse(Self.emptyMonitoringFile(), fileType: fileType)
            guard let result, case .sleep = result else {
                Issue.record("expected sleep result for \(fileType)")
                continue
            }
        }
    }

    @Test
    func routesHrvStatusFilesToTheHrvParser() throws {
        let result = try FitParserRegistry.parse(Self.emptyMonitoringFile(), fileType: .hrvStatus)
        guard let result, case .hrv = result else {
            Issue.record("expected hrv result")
            return
        }
    }

    @Test
    func routesWeightAndBloodPressureFilesToTheVitalsParser() throws {
        for fileType in [GarminFileType.weight, .bloodPressure] {
            let result = try FitParserRegistry.parse(Self.emptyMonitoringFile(), fileType: fileType)
            guard let result, case .vitals = result else {
                Issue.record("expected vitals result for \(fileType)")
                continue
            }
        }
    }

    @Test
    func returnsNilForFileTypesWithoutTypedParsers() throws {
        for fileType in [GarminFileType.ecg, .glucose, .deviceXml, .prg, .ulfLogs] {
            let result = try FitParserRegistry.parse(Self.emptyMonitoringFile(), fileType: fileType)
            #expect(result == nil)
        }
    }

    @Test
    func propagatesParseFailures() {
        do {
            _ = try FitParserRegistry.parse([0, 1, 2, 3], fileType: .activity)
            Issue.record("expected the parse to throw")
        } catch {
            // Expected: the bytes are not a valid FIT file.
        }
    }

    static func emptyActivityFile() -> [UInt8] {
        let encoder = Encoder()
        let fileId = FileIdMesg()
        try? fileId.setType(.activity)
        encoder.write(mesg: fileId)
        return [UInt8](encoder.close())
    }

    static func emptyMonitoringFile() -> [UInt8] {
        let encoder = Encoder()
        let fileId = FileIdMesg()
        try? fileId.setType(.monitoringA)
        encoder.write(mesg: fileId)
        return [UInt8](encoder.close())
    }
}
