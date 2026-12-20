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

public struct FitSleepAssessment: Equatable, Sendable {
    public let date: Date?
    public let overallScore: UInt8?
    public let deepScore: UInt8?
    public let lightScore: UInt8?
    public let remScore: UInt8?
    public let awakeScore: UInt8?
    public let durationScore: UInt8?
    public let qualityScore: UInt8?
    public let recoveryScore: UInt8?

    public init(
        date: Date?,
        overallScore: UInt8?,
        deepScore: UInt8?,
        lightScore: UInt8?,
        remScore: UInt8?,
        awakeScore: UInt8?,
        durationScore: UInt8?,
        qualityScore: UInt8?,
        recoveryScore: UInt8?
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
    }
}
