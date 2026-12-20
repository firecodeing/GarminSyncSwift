/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios (GNU Affero General Public License
 version 3). */

#if canImport(HealthKit) && os(iOS)
import Foundation
import HealthKit
import Testing
@testable import HealthKitExport

@available(iOS 17, *)
@Suite("HealthKit export")
struct HealthKitExportTests {
    @Test(arguments: [
        ("running", HKWorkoutActivityType.running),
        ("run", HKWorkoutActivityType.running),
        ("walking", HKWorkoutActivityType.walking),
        ("walk", HKWorkoutActivityType.walking),
        ("cycling", HKWorkoutActivityType.cycling),
        ("bike", HKWorkoutActivityType.cycling),
        ("swimming", HKWorkoutActivityType.swimming),
        ("swim", HKWorkoutActivityType.swimming),
        ("hiking", HKWorkoutActivityType.hiking),
        ("yoga", HKWorkoutActivityType.yoga),
        ("strength", HKWorkoutActivityType.traditionalStrengthTraining),
        ("weights", HKWorkoutActivityType.traditionalStrengthTraining),
        ("elliptical", HKWorkoutActivityType.elliptical),
        ("rowing", HKWorkoutActivityType.rowing),
        ("unknown_sport", HKWorkoutActivityType.other),
    ])
    func workoutActivityTypeMapping(sport: String, expected: HKWorkoutActivityType) {
        #expect(HealthKitExporter.workoutActivityType(from: sport) == expected)
    }

    @Test
    func workoutActivityTypeMappingNilSport() {
        #expect(HealthKitExporter.workoutActivityType(from: nil) == .other)
    }

    @Test
    func shareTypesContainsExpectedTypes() {
        let types = HealthKitExporter.shareTypes
        #expect(types.contains(HKWorkoutType.workoutType()))
        #expect(types.contains(HKQuantityType.quantityType(forIdentifier: .heartRate)!))
        #expect(types.contains(HKQuantityType.quantityType(forIdentifier: .stepCount)!))
        #expect(types.contains(HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned)!))
        #expect(types.contains(HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN)!))
        #expect(types.contains(HKQuantityType.quantityType(forIdentifier: .bodyMass)!))
        #expect(types.contains(HKQuantityType.quantityType(forIdentifier: .bodyFatPercentage)!))
        #expect(types.contains(HKQuantityType.quantityType(forIdentifier: .bodyMassIndex)!))
        #expect(types.contains(HKCategoryType.categoryType(forIdentifier: .sleepAnalysis)!))
        // Blood pressure export is dropped (decision D4).
        #expect(!types.contains(HKQuantityType.quantityType(forIdentifier: .bloodPressureSystolic)!))
        #expect(!types.contains(HKQuantityType.quantityType(forIdentifier: .bloodPressureDiastolic)!))
    }
}
#endif
