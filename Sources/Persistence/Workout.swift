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
public final class Workout {
    public var title: String
    public var sport: String?
    public var startDate: Date
    public var endDate: Date?
    public var distance: Double?
    public var duration: TimeInterval?
    public var averageHeartRate: Int?
    public var maxHeartRate: Int?
    public var calories: Int?
    @Relationship
    public var device: Device?

    public init(
        title: String,
        startDate: Date,
        sport: String? = nil,
        endDate: Date? = nil,
        distance: Double? = nil,
        duration: TimeInterval? = nil,
        averageHeartRate: Int? = nil,
        maxHeartRate: Int? = nil,
        calories: Int? = nil,
        device: Device? = nil
    ) {
        self.title = title
        self.startDate = startDate
        self.sport = sport
        self.endDate = endDate
        self.distance = distance
        self.duration = duration
        self.averageHeartRate = averageHeartRate
        self.maxHeartRate = maxHeartRate
        self.calories = calories
        self.device = device
    }
}
#endif
