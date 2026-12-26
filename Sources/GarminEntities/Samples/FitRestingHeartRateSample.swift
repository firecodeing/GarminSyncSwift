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

public struct FitRestingHeartRateSample: Equatable, Sendable {
    public let date: Date?
    public let restingHeartRate: UInt8?
    public let currentDayRestingHeartRate: UInt8?

    public init(date: Date?, restingHeartRate: UInt8?, currentDayRestingHeartRate: UInt8?) {
        self.date = date
        self.restingHeartRate = restingHeartRate
        self.currentDayRestingHeartRate = currentDayRestingHeartRate
    }
}
