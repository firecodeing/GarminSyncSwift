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
