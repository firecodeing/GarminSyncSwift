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

public enum GarminTimeUtils {
    public static let garminTimeEpoch: UInt32 = 631_065_600

    public static func garminTimestampToDate(_ timestamp: UInt32) -> Date? {
        guard timestamp != 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(timestamp &+ garminTimeEpoch))
    }

    public static func dateToGarminTimestamp(_ date: Date) -> UInt32 {
        UInt32(date.timeIntervalSince1970) &- garminTimeEpoch
    }
}
