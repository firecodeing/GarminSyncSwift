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
public final class ActivityRecord {
    public var timestamp: Date
    public var heartRate: Int?
    public var cadence: Int?
    public var distance: Double?
    public var speed: Double?
    public var power: Int?
    public var altitude: Double?
    public var temperature: Int?
    public var latitude: Double?
    public var longitude: Double?
    @Relationship
    public var workout: Workout?
    @Relationship
    public var device: Device?

    public init(
        timestamp: Date,
        heartRate: Int? = nil,
        cadence: Int? = nil,
        distance: Double? = nil,
        speed: Double? = nil,
        power: Int? = nil,
        altitude: Double? = nil,
        temperature: Int? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        workout: Workout? = nil,
        device: Device? = nil
    ) {
        self.timestamp = timestamp
        self.heartRate = heartRate
        self.cadence = cadence
        self.distance = distance
        self.speed = speed
        self.power = power
        self.altitude = altitude
        self.temperature = temperature
        self.latitude = latitude
        self.longitude = longitude
        self.workout = workout
        self.device = device
    }
}
#endif
