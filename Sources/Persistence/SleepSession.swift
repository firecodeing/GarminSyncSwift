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
public final class SleepSession {
    public var startDate: Date
    public var endDate: Date?
    public var deepDuration: TimeInterval
    public var lightDuration: TimeInterval
    public var remDuration: TimeInterval
    public var awakeDuration: TimeInterval
    public var overallScore: Int?
    @Relationship
    public var device: Device?

    public init(
        startDate: Date,
        endDate: Date? = nil,
        deepDuration: TimeInterval = 0,
        lightDuration: TimeInterval = 0,
        remDuration: TimeInterval = 0,
        awakeDuration: TimeInterval = 0,
        overallScore: Int? = nil,
        device: Device? = nil
    ) {
        self.startDate = startDate
        self.endDate = endDate
        self.deepDuration = deepDuration
        self.lightDuration = lightDuration
        self.remDuration = remDuration
        self.awakeDuration = awakeDuration
        self.overallScore = overallScore
        self.device = device
    }
}
#endif
