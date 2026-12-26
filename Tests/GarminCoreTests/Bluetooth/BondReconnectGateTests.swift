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
import Testing
@testable import GarminCore

/// ``BondReconnectGate`` is Foundation-only and CoreBluetooth-free by design,
/// so these tests deliberately do not gate on `canImport(CoreBluetooth)`.
@Suite("Bond reconnect gate")
struct BondReconnectGateTests {
    @Test
    func firstReconnectAllowed() {
        var gate = BondReconnectGate()
        #expect(gate.consume() == true)
    }

    @Test
    func secondReconnectDenied() {
        var gate = BondReconnectGate()
        _ = gate.consume()
        // The one-per-device gate stays consumed: later reconnect requests
        // are denied and the connection keeps waiting in place.
        #expect(gate.consume() == false)
        #expect(gate.consume() == false)
    }
}
