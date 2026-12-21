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
@Model
public final class ActivitySample {
    public var timestamp: Date
    public var heartRate: Int?
    public var calories: Double?
    public var activeCalories: Int?
    public var steps: Int?
    public var distance: Double?
    public var activeTime: Double?
    public var cycles: Double?
    public var ascent: Double?
    public var descent: Double?
    public var moderateActivityMinutes: Int?
    public var vigorousActivityMinutes: Int?
    @Relationship
    public var device: Device?

    public init(
        timestamp: Date,
        heartRate: Int? = nil,
        calories: Double? = nil,
        activeCalories: Int? = nil,
        steps: Int? = nil,
        distance: Double? = nil,
        activeTime: Double? = nil,
        cycles: Double? = nil,
        ascent: Double? = nil,
        descent: Double? = nil,
        moderateActivityMinutes: Int? = nil,
        vigorousActivityMinutes: Int? = nil,
        device: Device? = nil
    ) {
        self.timestamp = timestamp
        self.heartRate = heartRate
        self.calories = calories
        self.activeCalories = activeCalories
        self.steps = steps
        self.distance = distance
        self.activeTime = activeTime
        self.cycles = cycles
        self.ascent = ascent
        self.descent = descent
        self.moderateActivityMinutes = moderateActivityMinutes
        self.vigorousActivityMinutes = vigorousActivityMinutes
        self.device = device
    }
}
#endif
