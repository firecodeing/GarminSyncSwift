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

import Foundation

public struct FitMonitoringSample: Equatable, Sendable {
    public let date: Date?
    /// The record's activity bucket (Gadgetbridge's computed activity
    /// type): the activityType field, else the low 5 bits of
    /// currentActivityTypeIntensity, else nil (the NOT_MEASURED bucket).
    /// Monitoring counters are cumulative per day per bucket, so the
    /// bucket identifies which counter a record re-states.
    public let activityType: Int?
    public let heartRate: UInt8?
    public let calories: UInt16?
    public let activeCalories: UInt16?
    public let steps: UInt32?
    public let distance: Double?
    public let cycles: Double?
    public let activeTime: Double?
    public let ascent: Double?
    public let descent: Double?
    public let moderateActivityMinutes: UInt16?
    public let vigorousActivityMinutes: UInt16?

    public init(
        date: Date?,
        activityType: Int?,
        heartRate: UInt8?,
        calories: UInt16?,
        activeCalories: UInt16?,
        steps: UInt32?,
        distance: Double?,
        cycles: Double?,
        activeTime: Double?,
        ascent: Double?,
        descent: Double?,
        moderateActivityMinutes: UInt16?,
        vigorousActivityMinutes: UInt16?
    ) {
        self.date = date
        self.activityType = activityType
        self.heartRate = heartRate
        self.calories = calories
        self.activeCalories = activeCalories
        self.steps = steps
        self.distance = distance
        self.cycles = cycles
        self.activeTime = activeTime
        self.ascent = ascent
        self.descent = descent
        self.moderateActivityMinutes = moderateActivityMinutes
        self.vigorousActivityMinutes = vigorousActivityMinutes
    }
}
