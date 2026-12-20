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
public final class SleepAssessmentEntry {
    public var date: Date
    public var overallScore: Int?
    public var deepScore: Int?
    public var lightScore: Int?
    public var remScore: Int?
    public var awakeScore: Int?
    public var durationScore: Int?
    public var qualityScore: Int?
    public var recoveryScore: Int?
    @Relationship
    public var device: Device?

    public init(
        date: Date,
        overallScore: Int? = nil,
        deepScore: Int? = nil,
        lightScore: Int? = nil,
        remScore: Int? = nil,
        awakeScore: Int? = nil,
        durationScore: Int? = nil,
        qualityScore: Int? = nil,
        recoveryScore: Int? = nil,
        device: Device? = nil
    ) {
        self.date = date
        self.overallScore = overallScore
        self.deepScore = deepScore
        self.lightScore = lightScore
        self.remScore = remScore
        self.awakeScore = awakeScore
        self.durationScore = durationScore
        self.qualityScore = qualityScore
        self.recoveryScore = recoveryScore
        self.device = device
    }
}
#endif
