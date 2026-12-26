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

/// One `max_met_data` record: the watch's maximum oxygen uptake estimate and the sport category it belongs to.
public struct FitVo2MaxSample: Equatable, Sendable {
    /// The record's timestamp, when it resolves.
    public let timestamp: Date?
    /// Milliliters of oxygen per kilogram per minute (scaled).
    public let vo2Max: Double?
    /// The sport category the estimate belongs to; nil when the raw value is unknown.
    public let category: FitMaxMetCategory?

    public init(
        timestamp: Date?,
        vo2Max: Double?,
        category: FitMaxMetCategory?
    ) {
        self.timestamp = timestamp
        self.vo2Max = vo2Max
        self.category = category
    }
}
