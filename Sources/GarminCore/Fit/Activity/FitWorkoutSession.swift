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

import FITSwiftSDK
import Foundation

public struct FitWorkoutSession: Equatable, Sendable {
    public let startTime: Date?
    public let endTime: Date?
    public let sport: Sport?
    public let totalDistance: Double?
    public let totalElapsedTime: Double?
    public let averageHeartRate: UInt8?
    public let maxHeartRate: UInt8?
    public let totalCalories: UInt16?

    public init(
        startTime: Date?,
        endTime: Date?,
        sport: Sport?,
        totalDistance: Double?,
        totalElapsedTime: Double?,
        averageHeartRate: UInt8?,
        maxHeartRate: UInt8?,
        totalCalories: UInt16?
    ) {
        self.startTime = startTime
        self.endTime = endTime
        self.sport = sport
        self.totalDistance = totalDistance
        self.totalElapsedTime = totalElapsedTime
        self.averageHeartRate = averageHeartRate
        self.maxHeartRate = maxHeartRate
        self.totalCalories = totalCalories
    }

    public var sportName: String? {
        sport.map { String(describing: $0) }
    }
}
