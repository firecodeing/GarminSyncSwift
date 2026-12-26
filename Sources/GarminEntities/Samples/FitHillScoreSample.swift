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

/// One `hill_score` record: the hill score of the last activity with its strength and endurance.
public struct FitHillScoreSample: Equatable, Sendable {
    /// The record's timestamp, when it resolves.
    public let timestamp: Date?
    public let hillEndurance: Int?
    public let hillScore: Int?
    public let hillStrength: Int?
    /// The record's level, stored raw (no defined value set).
    public let level: Int?

    public init(
        timestamp: Date?,
        hillEndurance: Int?,
        hillScore: Int?,
        hillStrength: Int?,
        level: Int?
    ) {
        self.timestamp = timestamp
        self.hillEndurance = hillEndurance
        self.hillScore = hillScore
        self.hillStrength = hillStrength
        self.level = level
    }
}
