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

public struct ReconnectPolicy: Equatable, Sendable {
    public let initialDelay: TimeInterval
    public let maxDelay: TimeInterval
    public private(set) var failedAttempts: UInt = 0

    public init(initialDelay: TimeInterval = 2.0, maxDelay: TimeInterval = 64.0) {
        self.initialDelay = max(0, initialDelay)
        self.maxDelay = max(self.initialDelay, maxDelay)
    }

    public mutating func nextDelay() -> TimeInterval {
        let delay: TimeInterval
        if failedAttempts == 0 {
            delay = 0
        } else {
            var backoff = initialDelay
            var doublings = failedAttempts - 1
            while doublings > 0, backoff < maxDelay {
                backoff = min(backoff * 2, maxDelay)
                doublings -= 1
            }
            delay = backoff
        }
        failedAttempts += 1
        return delay
    }

    public mutating func reset() {
        failedAttempts = 0
    }
}
