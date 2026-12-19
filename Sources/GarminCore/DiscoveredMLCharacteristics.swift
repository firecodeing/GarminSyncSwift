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

public struct DiscoveredMLCharacteristics: Equatable, Sendable {
    public let notifiable: Set<UUID>
    public let writable: Set<UUID>

    public init(notifiable: Set<UUID>, writable: Set<UUID>) {
        self.notifiable = notifiable
        self.writable = writable
    }

    public func selectPair() -> (receive: UUID, transmit: UUID)? {
        for (receive, transmit) in zip(GarminML.receiveCharacteristics, GarminML.transmitCharacteristics) {
            if notifiable.contains(receive), writable.contains(transmit) {
                return (receive, transmit)
            }
        }
        for receive in GarminML.receiveCharacteristics {
            guard notifiable.contains(receive), writable.contains(receive) else { continue }
            return (receive, receive)
        }
        return nil
    }
}
