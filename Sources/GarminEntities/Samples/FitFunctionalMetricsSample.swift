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

/// One `functional_metrics` record: the threshold powers and lactate-threshold heart rates.
public struct FitFunctionalMetricsSample: Equatable, Sendable {
    /// The record's timestamp, when it resolves.
    public let timestamp: Date?
    public let cyclingLactateThresholdHr: Int?
    public let functionalThresholdPower: Int?
    public let runningLactateThresholdHr: Int?
    public let runningThresholdPower: Int?

    public init(
        timestamp: Date?,
        cyclingLactateThresholdHr: Int?,
        functionalThresholdPower: Int?,
        runningLactateThresholdHr: Int?,
        runningThresholdPower: Int?
    ) {
        self.timestamp = timestamp
        self.cyclingLactateThresholdHr = cyclingLactateThresholdHr
        self.functionalThresholdPower = functionalThresholdPower
        self.runningLactateThresholdHr = runningLactateThresholdHr
        self.runningThresholdPower = runningThresholdPower
    }
}
