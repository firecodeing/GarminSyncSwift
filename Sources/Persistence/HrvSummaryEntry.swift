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
public final class HrvSummaryEntry {
    public var date: Date
    public var weeklyAverage: Double?
    public var lastNightAverage: Double?
    public var baselineLowUpper: Double?
    public var baselineBalancedLower: Double?
    public var baselineBalancedUpper: Double?
    @Relationship
    public var device: Device?

    public init(
        date: Date,
        weeklyAverage: Double? = nil,
        lastNightAverage: Double? = nil,
        baselineLowUpper: Double? = nil,
        baselineBalancedLower: Double? = nil,
        baselineBalancedUpper: Double? = nil,
        device: Device? = nil
    ) {
        self.date = date
        self.weeklyAverage = weeklyAverage
        self.lastNightAverage = lastNightAverage
        self.baselineLowUpper = baselineLowUpper
        self.baselineBalancedLower = baselineBalancedLower
        self.baselineBalancedUpper = baselineBalancedUpper
        self.device = device
    }
}
#endif
