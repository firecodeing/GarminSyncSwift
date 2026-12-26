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

/// One `training_readiness` record: how ready the body is for training.
public struct FitTrainingReadinessSample: Equatable, Sendable {
    /// The record's timestamp, when it resolves.
    public let timestamp: Date?
    public let trainingReadiness: Int?
    /// The record's level, stored raw (no defined value set).
    public let level: Int?

    public init(
        timestamp: Date?,
        trainingReadiness: Int?,
        level: Int?
    ) {
        self.timestamp = timestamp
        self.trainingReadiness = trainingReadiness
        self.level = level
    }
}
