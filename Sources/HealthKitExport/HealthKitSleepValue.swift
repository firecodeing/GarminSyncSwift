#if canImport(HealthKit)
import Foundation
import GarminCore
import HealthKit

/// Maps a sleep stage to its HealthKit sleep analysis value using the
/// `HKCategoryValueSleepAnalysis` enum cases, so no raw value is hardcoded.
/// Guarded with `canImport(HealthKit)`, so the mapping is testable under
/// `swift test`.
enum HealthKitSleepValue {
    static func value(for stage: SleepStage) -> HKCategoryValueSleepAnalysis {
        switch stage {
        case .awake: return .awake
        case .light: return .asleepCore
        case .deep: return .asleepDeep
        case .rem: return .asleepREM
        }
    }
}
#endif
