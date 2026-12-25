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

import FITSwiftSDK
import Foundation

public struct FitActivityData: Equatable, Sendable {
    public let sessions: [FitWorkoutSession]
    public let records: [FitActivityRecord]
    public let laps: [FitWorkoutLap]
    public let sports: [Sport]
    public let events: [FitActivityEvent]
    public let timeInZones: [FitTimeInZone]
    /// The watch's heart-rate zone configuration when the file carries the
    /// `zones_target`/`hr_zone` rows; nil otherwise.
    public let hrZoneConfig: FitHrZoneConfig?

    public init(
        sessions: [FitWorkoutSession],
        records: [FitActivityRecord],
        laps: [FitWorkoutLap],
        sports: [Sport],
        events: [FitActivityEvent],
        timeInZones: [FitTimeInZone],
        hrZoneConfig: FitHrZoneConfig? = nil
    ) {
        self.sessions = sessions
        self.records = records
        self.laps = laps
        self.sports = sports
        self.events = events
        self.timeInZones = timeInZones
        self.hrZoneConfig = hrZoneConfig
    }
}
