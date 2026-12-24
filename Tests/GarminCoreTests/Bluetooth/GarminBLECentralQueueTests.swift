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

/// Observes the queue each central delegate callback is delivered on.
private final class RecordingCentralDelegate: GarminBLECentralDelegate {
    struct CallbackObservation {
        let state: CBManagerState
        let onMainThread: Bool
        let onDelegateQueue: Bool
    }

    private let lock = NSLock()
    private var bufferedStates: [CBManagerState] = []
    private var stateWaiters: [CheckedContinuation<CBManagerState, Never>] = []
    private var lastObservation: CallbackObservation?

    func garminCentral(_ central: GarminBLECentral, didUpdateState state: CBManagerState) {
        let observation = CallbackObservation(
            state: state,
            onMainThread: Thread.current.isMainThread,
            onDelegateQueue: DispatchQueue.getSpecific(key: GarminBLECentral.delegateQueueKey) != nil
        )
        lock.lock()
        lastObservation = observation
        if stateWaiters.isEmpty {
            bufferedStates.append(state)
            lock.unlock()
        } else {
            let waiter = stateWaiters.removeFirst()
            lock.unlock()
            waiter.resume(returning: state)
        }
    }

    func lastCallbackObservation() -> CallbackObservation? {
        lock.lock()
        defer { lock.unlock() }
        return lastObservation
    }

    /// Suspends until the next state-update callback; each callback resumes
    /// exactly one waiter, and states arriving with no waiter are buffered.
    func nextStateUpdate() async -> CBManagerState {
        await withCheckedContinuation { continuation in
            lock.lock()
            if !bufferedStates.isEmpty {
                let state = bufferedStates.removeFirst()
                lock.unlock()
                continuation.resume(returning: state)
            } else {
                stateWaiters.append(continuation)
                lock.unlock()
            }
        }
    }
}

@Suite("BLE central delegate queue")
struct GarminBLECentralQueueTests {
    @Test
    func delegateCallbacksArriveOnDedicatedSerialQueueNotMain() async {
        let delegate = RecordingCentralDelegate()
        let central = GarminBLECentral(delegate: delegate, onGFDIPacket: { _ in })
        _ = await delegate.nextStateUpdate()
        let observation = delegate.lastCallbackObservation()
        #expect(observation?.onDelegateQueue == true)
        #expect(observation?.onMainThread == false)
        #expect(central.delegateQueue.label == "com.garminsync.ble.central")
        #expect(central.delegateQueue.label != DispatchQueue.main.label)
    }

    @Test
    func delegateQueueProcessesBlocksSerially() async {
        let central = GarminBLECentral(onGFDIPacket: { _ in })
        let lock = NSLock()
        var order: [Int] = []
        let total = 100
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            for index in 0..<total {
                central.delegateQueue.async {
                    lock.lock()
                    order.append(index)
                    let finished = order.count == total
                    lock.unlock()
                    if finished {
                        continuation.resume()
                    }
                }
            }
        }
        #expect(order == Array(0..<total))
    }

    @Test
    func centralStateTransitionsAreReportedConsistently() async {
        let delegate = RecordingCentralDelegate()
        let central = GarminBLECentral(delegate: delegate, onGFDIPacket: { _ in })
        let reported = await delegate.nextStateUpdate()
        #expect(reported == central.state)
    }

    @Test
    func preconcurrencyCoreBluetoothInvariantCallbacksStayOffMainThread() async {
        // Runtime expression of the documented invariant for
        // `@preconcurrency import CoreBluetooth` (see GarminBLECentral): the
        // delegate callback receives CoreBluetooth types without any hop to
        // the main thread — it is observed on the dedicated serial queue.
        let delegate = RecordingCentralDelegate()
        let central = GarminBLECentral(delegate: delegate, onGFDIPacket: { _ in })
        _ = await delegate.nextStateUpdate()
        let observation = delegate.lastCallbackObservation()
        #expect(observation?.onMainThread == false)
        #expect(observation?.onDelegateQueue == true)
        // Compile-time half of the invariant: the delegate protocol is
        // non-isolated, so this synchronous call from a nonisolated context
        // only compiles while conformers can run on the BLE delegate queue.
        _ = delegateCallbackIsNonisolated as (GarminBLECentralDelegate, GarminBLECentral) -> Void
    }
}

// Compile-time contract: fails to compile if GarminBLECentralDelegate
// becomes Main-actor-isolated, because Swift 6 rejects the synchronous call
// from this nonisolated context.
private func delegateCallbackIsNonisolated(
    _ delegate: GarminBLECentralDelegate,
    _ central: GarminBLECentral
) {
    delegate.garminCentral(central, didUpdateState: .poweredOn)
}
#endif
