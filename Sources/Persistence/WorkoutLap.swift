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
public final class WorkoutLap {
    public var startTime: Date?
    public var duration: Double?
    public var distance: Double?
    public var averageHeartRate: Int?
    public var maxHeartRate: Int?
    @Relationship
    public var workout: Workout?
    @Relationship
    public var device: Device?

    public init(
        startTime: Date? = nil,
        duration: Double? = nil,
        distance: Double? = nil,
        averageHeartRate: Int? = nil,
        maxHeartRate: Int? = nil,
        workout: Workout? = nil,
        device: Device? = nil
    ) {
        self.startTime = startTime
        self.duration = duration
        self.distance = distance
        self.averageHeartRate = averageHeartRate
        self.maxHeartRate = maxHeartRate
        self.workout = workout
        self.device = device
    }
}
#endif
