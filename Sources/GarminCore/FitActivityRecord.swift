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

public struct FitActivityRecord: Equatable, Sendable {
    public let timestamp: Date?
    public let heartRate: UInt8?
    public let cadence: UInt8?
    public let distance: Double?
    public let speed: Double?
    public let power: UInt16?
    public let altitude: Double?
    public let temperature: Int8?
    public let latitude: Double?
    public let longitude: Double?

    public init(
        timestamp: Date?,
        heartRate: UInt8?,
        cadence: UInt8?,
        distance: Double?,
        speed: Double?,
        power: UInt16?,
        altitude: Double?,
        temperature: Int8?,
        latitude: Double?,
        longitude: Double?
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
    }

    /// Converts FIT semicircles to decimal degrees.
    public static func degrees(fromSemicircles value: Int32?) -> Double? {
        guard let value else { return nil }
        return Double(value) * (180.0 / 2_147_483_648.0)
    }
}
