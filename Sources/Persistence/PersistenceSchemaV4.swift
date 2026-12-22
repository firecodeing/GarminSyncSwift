#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
public enum PersistenceSchemaV4: VersionedSchema {
    public static var models: [any PersistentModel.Type] {
        [
            Device.self,
            ActivitySample.self,
            Workout.self,
            SleepSession.self,
            SleepStageEvent.self,
            PaiScore.self,
            ActivityRecord.self,
            WorkoutLap.self,
            StressSample.self,
            BodyBatterySample.self,
            Spo2Sample.self,
            RespirationRateSample.self,
            HrvSample.self,
            RestingHeartRateEntry.self,
            RestingMetabolicRateEntry.self,
            SleepAssessmentEntry.self,
            NapEntry.self,
            SleepDisruptionEntry.self,
            HrvSummaryEntry.self,
            WeightEntry.self,
            BloodPressureEntry.self,
        ]
    }

    public static var versionIdentifier: Schema.Version { Schema.Version(4, 0, 0) }
}
#endif
