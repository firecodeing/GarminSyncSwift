#if canImport(HealthKit)
import Foundation
import GarminCore
import HealthKit

/// Maps a sleep stage to its HealthKit sleep analysis value using the
/// `HKCategoryValueSleepAnalysis` enum cases, so no raw value is hardcoded.
/// Guarded with `canImport(HealthKit)` and annotated for macOS 13, where
/// HealthKit is importable, so the mapping is testable under `swift test`.
@available(iOS 17, macOS 13, *)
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
