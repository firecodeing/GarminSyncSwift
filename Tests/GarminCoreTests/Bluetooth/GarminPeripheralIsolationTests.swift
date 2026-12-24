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
import Foundation
import Testing
@testable import GarminCore

// Compile-time contracts for the Phase 1 de-isolation (R4/R5): these helpers
// live in a nonisolated context and call the types' members synchronously.
// Swift 6 rejects such calls if any of the types regains @MainActor
// isolation, so the BLEKitTests build itself guards the de-isolation of the
// central, the peripheral connection, and the transport. Runtime
// confinement of peripheral-level callbacks additionally requires a real
// BLE connection and is validated on-device (no Bluetooth hardware in the
// package test environment).
private func centralSurfaceIsNonisolated(_ central: GarminBLECentral) -> CBManagerState {
    central.state
}

private func connectionSurfaceIsNonisolated(_ connection: GarminPeripheralConnection) -> UUID {
    connection.identifier
}

private func transportSurfaceIsNonisolated(_ transport: GarminPeripheralTransport) -> CBUUID {
    transport.transmitCBUUID
}

@Suite("BLEKit de-isolation")
struct GarminPeripheralIsolationTests {
    @Test
    func centralConnectionAndTransportAreNonisolated() {
        // Referencing the helpers above is itself the compile-time check:
        // they only compile in this nonisolated context while the types are
        // free of @MainActor isolation.
        _ = centralSurfaceIsNonisolated as (GarminBLECentral) -> CBManagerState
        _ = connectionSurfaceIsNonisolated as (GarminPeripheralConnection) -> UUID
        _ = transportSurfaceIsNonisolated as (GarminPeripheralTransport) -> CBUUID
    }
}
#endif
