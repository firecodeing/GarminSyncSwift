/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift port for garmin_sync_ios.

 This file is part of Gadgetbridge, ported under the terms of the
 GNU Affero General Public License as published by the Free Software
 Foundation, either version 3 of the License, or (at your option) any
 later version.

 This program is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU Affero General Public License for more details.

 You should have received a copy of the GNU Affero General Public License
 along with this program.  If not, see <https://www.gnu.org/licenses/>. */

#if canImport(HealthKit) && os(iOS)
import Foundation
import GarminCore
import HealthKit

@available(iOS 17, *)
public final class HealthKitExporter: @unchecked Sendable {
    private let healthStore: HKHealthStore

    public init(healthStore: HKHealthStore = HKHealthStore()) {
        self.healthStore = healthStore
    }

    /// Types this exporter writes to HealthKit.
    public static var shareTypes: Set<HKSampleType> {
        var types: Set<HKSampleType> = []
        if let t = HKQuantityType.quantityType(forIdentifier: .heartRate) { types.insert(t) }
        if let t = HKQuantityType.quantityType(forIdentifier: .stepCount) { types.insert(t) }
        if let t = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) { types.insert(t) }
        if let t = HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning) { types.insert(t) }
        if let t = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN) { types.insert(t) }
        if let t = HKQuantityType.quantityType(forIdentifier: .bodyMass) { types.insert(t) }
        if let t = HKQuantityType.quantityType(forIdentifier: .bodyFatPercentage) { types.insert(t) }
        if let t = HKQuantityType.quantityType(forIdentifier: .bodyMassIndex) { types.insert(t) }
        if let t = HKCategoryType.categoryType(forIdentifier: .sleepAnalysis) { types.insert(t) }
        types.insert(HKWorkoutType.workoutType())
        return types
    }

    /// Request HealthKit authorization for all export types.
    public func requestAuthorization() async throws {
        try await healthStore.requestAuthorization(toShare: Self.shareTypes, read: [])
    }

    /// Export a workout to HealthKit.
    public func exportWorkout(
        title: String,
        sport: String?,
        startDate: Date,
        endDate: Date?
    ) async throws {
        let activityType = Self.workoutActivityType(from: sport)
        let end = endDate ?? startDate
        let hkWorkout = HKWorkout(
            activityType: activityType,
            start: startDate,
            end: end
        )
        try await healthStore.save(hkWorkout)
    }

    /// Export heart rate, steps, calories, distance, and active time as quantity samples.
    public func exportActivitySample(
        timestamp: Date,
        heartRate: Int?,
        calories: Double?,
        steps: Int?,
        distance: Double?,
        activeTime: Double?
    ) async throws {
        if let heartRate, heartRate > 0, let hrType = HKQuantityType.quantityType(forIdentifier: .heartRate) {
            let quantity = HKQuantity(
                unit: HKUnit.count().unitDivided(by: HKUnit.minute()),
                doubleValue: Double(heartRate)
            )
            let sample = HKQuantitySample(type: hrType, quantity: quantity, start: timestamp, end: timestamp)
            try await healthStore.save(sample)
        }
        if let steps, let stepType = HKQuantityType.quantityType(forIdentifier: .stepCount) {
            let quantity = HKQuantity(unit: HKUnit.count(), doubleValue: Double(steps))
            let sample = HKQuantitySample(type: stepType, quantity: quantity, start: timestamp, end: timestamp)
            try await healthStore.save(sample)
        }
        if let calories, let energyType = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) {
            let quantity = HKQuantity(unit: HKUnit.kilocalorie(), doubleValue: calories)
            let sample = HKQuantitySample(type: energyType, quantity: quantity, start: timestamp, end: timestamp)
            try await healthStore.save(sample)
        }
        if let distance, let distanceType = HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning) {
            let quantity = HKQuantity(unit: HKUnit.meter(), doubleValue: distance)
            let sample = HKQuantitySample(type: distanceType, quantity: quantity, start: timestamp, end: timestamp)
            try await healthStore.save(sample)
        }
    }

    /// Export a sleep session as sleep analysis category samples.
    /// Raw values: awake=2, coreSleep(light)=4, deepSleep=5, remSleep=6
    public func exportSleepSession(
        startDate: Date,
        deepDuration: TimeInterval,
        lightDuration: TimeInterval,
        remDuration: TimeInterval,
        awakeDuration: TimeInterval
    ) async throws {
        guard let sleepType = HKCategoryType.categoryType(forIdentifier: .sleepAnalysis) else { return }
        var cursor = startDate
        let stages: [(value: Int, duration: TimeInterval)] = [
            (2, awakeDuration),
            (4, lightDuration),
            (5, deepDuration),
            (6, remDuration),
        ]
        for (value, duration) in stages where duration > 0 {
            let endDate = cursor.addingTimeInterval(duration)
            let sample = HKCategorySample(type: sleepType, value: value, start: cursor, end: endDate)
            try await healthStore.save(sample)
            cursor = endDate
        }
    }

    /// Export a parsed HRV sample as a heart rate variability quantity sample.
    /// Samples with a missing timestamp or value are skipped.
    public func exportHrvSample(_ sample: FitHrvSample) async throws {
        guard
            let date = sample.timestamp, let value = sample.value,
            let hrType = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN) else { return }
        let quantity = HKQuantity(unit: HKUnit.secondUnit(with: .milli), doubleValue: value)
        let hkSample = HKQuantitySample(type: hrType, quantity: quantity, start: date, end: date)
        try await healthStore.save(hkSample)
    }

    /// Export a parsed weight sample with the body measurements that are
    /// present (body mass, body fat percentage, body mass index). Samples
    /// with a missing date are skipped.
    public func exportWeightSample(_ sample: FitWeightSample) async throws {
        guard let date = sample.date else { return }
        if let weight = sample.weight, let massType = HKQuantityType.quantityType(forIdentifier: .bodyMass) {
            let quantity = HKQuantity(unit: HKUnit.gramUnit(with: .kilo), doubleValue: weight)
            let hkSample = HKQuantitySample(type: massType, quantity: quantity, start: date, end: date)
            try await healthStore.save(hkSample)
        }
        if
            let percentFat = sample.percentFat,
            let fatType = HKQuantityType.quantityType(forIdentifier: .bodyFatPercentage)
        {
            let quantity = HKQuantity(unit: HKUnit.percent(), doubleValue: percentFat)
            let hkSample = HKQuantitySample(type: fatType, quantity: quantity, start: date, end: date)
            try await healthStore.save(hkSample)
        }
        if let bmi = sample.bmi, let bmiType = HKQuantityType.quantityType(forIdentifier: .bodyMassIndex) {
            let quantity = HKQuantity(unit: HKUnit.count(), doubleValue: bmi)
            let hkSample = HKQuantitySample(type: bmiType, quantity: quantity, start: date, end: date)
            try await healthStore.save(hkSample)
        }
    }

    /// Export a parsed sleep session with individual sleep events.
    public func exportSleepSession(_ session: FitSleepSession) async throws {
        guard let sleepType = HKCategoryType.categoryType(forIdentifier: .sleepAnalysis) else { return }
        for event in session.events {
            guard let value = Self.healthKitSleepValue(for: event.stage) else { continue }
            let sample = HKCategorySample(
                type: sleepType,
                value: value,
                start: event.startDate,
                end: event.endDate
            )
            try await healthStore.save(sample)
        }
    }

    private static func healthKitSleepValue(for stage: SleepStage) -> Int? {
        switch stage {
        case .awake: return 2
        case .light: return 4
        case .deep: return 5
        case .rem: return 6
        }
    }

    // MARK: - Sport mapping

    static func workoutActivityType(from sport: String?) -> HKWorkoutActivityType {
        guard let sport = sport?.lowercased() else { return .other }
        switch sport {
        case "running", "run": return .running
        case "walking", "walk": return .walking
        case "cycling", "bike", "biking", "bicycle": return .cycling
        case "swimming", "swim": return .swimming
        case "hiking", "hike": return .hiking
        case "yoga": return .yoga
        case "strength", "strength_training", "strengthtraining", "weights": return .traditionalStrengthTraining
        case "elliptical": return .elliptical
        case "rowing", "rower", "row": return .rowing
        case "funcional_training", "functional_training": return .functionalStrengthTraining
        case "cross_training", "crosstraining": return .crossTraining
        default: return .other
        }
    }
}
#endif
