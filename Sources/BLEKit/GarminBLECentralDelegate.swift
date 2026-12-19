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

#if canImport(CoreBluetooth)
import CoreBluetooth

public protocol GarminBLECentralDelegate: AnyObject {
    func garminCentral(_ central: GarminBLECentral, didUpdateState state: CBManagerState)
    func garminCentral(_ central: GarminBLECentral, didDiscover device: DiscoveredGarminDevice)
    func garminCentral(_ central: GarminBLECentral, didConnect connection: GarminPeripheralConnection)
    func garminCentral(
        _ central: GarminBLECentral,
        didDisconnect connection: GarminPeripheralConnection,
        willAttemptReconnect: Bool
    )
    func garminCentral(
        _ central: GarminBLECentral,
        didFailToConnect device: DiscoveredGarminDevice,
        error: (any Error)?
    )
}

extension GarminBLECentralDelegate {
    public func garminCentral(_ central: GarminBLECentral, didUpdateState state: CBManagerState) {}

    public func garminCentral(_ central: GarminBLECentral, didDiscover device: DiscoveredGarminDevice) {}

    public func garminCentral(_ central: GarminBLECentral, didConnect connection: GarminPeripheralConnection) {}

    public func garminCentral(
        _ central: GarminBLECentral,
        didDisconnect connection: GarminPeripheralConnection,
        willAttemptReconnect: Bool
    ) {}

    public func garminCentral(
        _ central: GarminBLECentral,
        didFailToConnect device: DiscoveredGarminDevice,
        error: (any Error)?
    ) {}
}
#endif
