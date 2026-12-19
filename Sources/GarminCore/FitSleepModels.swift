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

public enum SleepStage: String, Sendable {
    case awake
    case light
    case deep
    case rem
}

public struct FitSleepEvent: Equatable, Sendable {
    public let startDate: Date
    public let endDate: Date
    public let stage: SleepStage

    public init(startDate: Date, endDate: Date, stage: SleepStage) {
        self.startDate = startDate
        self.endDate = endDate
        self.stage = stage
    }
}

public struct FitSleepSession: Equatable, Sendable {
    public let inBedStartDate: Date
    public let inBedEndDate: Date
    public let events: [FitSleepEvent]

    public init(inBedStartDate: Date, inBedEndDate: Date, events: [FitSleepEvent]) {
        self.inBedStartDate = inBedStartDate
        self.inBedEndDate = inBedEndDate
        self.events = events
    }
}
