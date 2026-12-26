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

/// What a watch that does not stage sleep (#4048) said about one minute.
/// The raw values match Gadgetbridge's `SleepMinuteKind` codes.
public enum FitRawSleepKind: Int, CaseIterable, Sendable {
    /// Heart rate and movement, left for the estimator to classify.
    case raw = 0
    /// The watch was sure the wearer was awake.
    case awake = 1
    /// Not worn, or no signal.
    case unmeasurable = 2
}

/// One minute of the raw sleep stream of a watch that does not stage sleep.
/// Port of Gadgetbridge's `SleepMinute`: only movement and heart rate are
/// used by the estimator.
public struct FitRawSleepMinute: Equatable, Sendable {
    public let time: Date
    public let kind: FitRawSleepKind
    /// Movement count for the minute; zero when still. Ignored unless the
    /// kind is raw.
    public let movement: Float
    /// Beats per minute, or nil when the row carried none.
    public let heartRate: Float?

    public init(time: Date, kind: FitRawSleepKind, movement: Float = 0, heartRate: Float? = nil) {
        self.time = time
        self.kind = kind
        self.movement = movement
        self.heartRate = heartRate
    }
}
