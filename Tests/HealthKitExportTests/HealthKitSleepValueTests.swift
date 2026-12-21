/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios (GNU Affero General Public License
 version 3). */

#if canImport(HealthKit)
import Foundation
import HealthKit
import Testing
@testable import GarminCore
@testable import HealthKitExport

@Suite("HealthKit sleep value mapping")
struct HealthKitSleepValueTests {
    @Test
    func mapsEveryStageToHealthKitEnumRawValue() {
        guard #available(macOS 13, iOS 17, *) else { return }
        #expect(
            HealthKitSleepValue.value(for: .awake).rawValue == HKCategoryValueSleepAnalysis.awake.rawValue
        )
        #expect(
            HealthKitSleepValue.value(for: .light).rawValue == HKCategoryValueSleepAnalysis.asleepCore.rawValue
        )
        #expect(
            HealthKitSleepValue.value(for: .deep).rawValue == HKCategoryValueSleepAnalysis.asleepDeep.rawValue
        )
        #expect(
            HealthKitSleepValue.value(for: .rem).rawValue == HKCategoryValueSleepAnalysis.asleepREM.rawValue
        )
    }
}
#endif
