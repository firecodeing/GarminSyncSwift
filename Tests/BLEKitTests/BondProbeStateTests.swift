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
@testable import BLEKit

/// ``BondProbeState`` is Foundation-only and CoreBluetooth-free by design,
/// so these tests deliberately do not gate on `canImport(CoreBluetooth)`.
@Suite("Bond probe state")
struct BondProbeStateTests {
    private let characteristicA = UUID()
    private let characteristicB = UUID()
    private let characteristicC = UUID()

    @Test
    func successfulReadAdvancesToNextCharacteristic() {
        var state = BondProbeState(characteristics: [characteristicA, characteristicB, characteristicC])
        let first = state.record(event: .readSucceeded(characteristic: characteristicA, value: [0x01]))
        #expect(first == .readNext(characteristic: characteristicB))
        let second = state.record(event: .readSucceeded(characteristic: characteristicB, value: [0x02]))
        #expect(second == .readNext(characteristic: characteristicC))
    }

    @Test
    func allReadsSucceedFallsBackToHandshake() {
        var state = BondProbeState(characteristics: [characteristicA, characteristicB])
        _ = state.record(event: .readSucceeded(characteristic: characteristicA, value: []))
        let last = state.record(event: .readSucceeded(characteristic: characteristicB, value: []))
        #expect(last == .fallbackNoProtectedCharacteristic)
        // The probe is settled: later callbacks are ignored.
        let late = state.record(event: .readSucceeded(characteristic: characteristicB, value: []))
        #expect(late == .ignored)
    }

    @Test
    func insufficientSecurityFreezesBondTarget() {
        var state = BondProbeState(characteristics: [characteristicA, characteristicB])
        let action = state.record(event: .readFailedInsufficientSecurity(characteristic: characteristicA))
        #expect(action == .awaitBond(characteristic: characteristicA, delay: 1))
        #expect(state.bondTarget == characteristicA)
        #expect(state.bondAttempts == 1)
        #expect(state.currentCharacteristic == characteristicA)
    }

    @Test
    func bondTargetSuccessEstablishesBond() {
        var state = BondProbeState(characteristics: [characteristicA, characteristicB])
        _ = state.record(event: .readFailedInsufficientSecurity(characteristic: characteristicA))
        let established = state.record(event: .readSucceeded(characteristic: characteristicA, value: [0xFF]))
        #expect(established == .bondEstablished(characteristic: characteristicA))
        // The probe is settled: later callbacks are ignored.
        let late = state.record(event: .readFailedInsufficientSecurity(characteristic: characteristicA))
        #expect(late == .ignored)
    }

    @Test
    func bondTargetRetryBackoffContinuesWithoutAttemptCap() {
        var state = BondProbeState(characteristics: [characteristicA])
        let frozen = state.record(event: .readFailedInsufficientSecurity(characteristic: characteristicA))
        #expect(frozen == .awaitBond(characteristic: characteristicA, delay: 1))
        // The bond wait backs off 1s/2s/4s then holds at 4s with NO attempt
        // cap: many failures still schedule another retry.
        var delays: [TimeInterval] = []
        for _ in 0..<8 {
            let action = state.record(event: .readFailedInsufficientSecurity(characteristic: characteristicA))
            guard case .awaitBond(_, let delay) = action else {
                Issue.record("expected .awaitBond, got \(action)")
                return
            }
            delays.append(delay)
        }
        #expect(delays == [2, 4, 4, 4, 4, 4, 4, 4])
    }

    @Test
    func deadlineExpiryFailsProbe() {
        let start = Date()
        var state = BondProbeState(characteristics: [characteristicA], startDate: start)
        _ = state.record(event: .readFailedInsufficientSecurity(characteristic: characteristicA), at: start)
        // The pending bond wait's callback arrives past the 60s deadline.
        let expired = state.record(
            event: .readFailedInsufficientSecurity(characteristic: characteristicA),
            at: start.addingTimeInterval(61)
        )
        guard case .failed(let reason) = expired else {
            Issue.record("expected .failed, got \(expired)")
            return
        }
        #expect(reason.contains("deadline"))
        // The probe is settled now: later callbacks are ignored.
        let late = state.record(
            event: .readSucceeded(characteristic: characteristicA, value: []),
            at: start.addingTimeInterval(62)
        )
        #expect(late == .ignored)
    }

    @Test
    func declineSurfaceAsOtherErrorFailsImmediately() {
        var state = BondProbeState(characteristics: [characteristicA, characteristicB])
        _ = state.record(event: .readFailedInsufficientSecurity(characteristic: characteristicA))
        // The user declined the pairing dialog: the read on the bond target
        // fails with another error and the probe fails at once.
        let failed = state.record(event: .readFailedOther(characteristic: characteristicA, detail: "not authorized"))
        guard case .failed(let reason) = failed else {
            Issue.record("expected .failed, got \(failed)")
            return
        }
        #expect(reason.contains("not authorized"))
    }

    @Test
    func otherErrorOnUnfrozenCharacteristicAdvances() {
        var state = BondProbeState(characteristics: [characteristicA, characteristicB, characteristicC])
        let advanced = state.record(event: .readFailedOther(characteristic: characteristicA, detail: "timeout"))
        #expect(advanced == .readNext(characteristic: characteristicB))
        // The probe continues with the next characteristic.
        let next = state.record(event: .readSucceeded(characteristic: characteristicB, value: []))
        #expect(next == .readNext(characteristic: characteristicC))
    }

    @Test
    func beforeInPlaceBoundAwaitsBond() {
        let start = Date()
        var state = BondProbeState(characteristics: [characteristicA], startDate: start)
        _ = state.record(event: .readFailedInsufficientSecurity(characteristic: characteristicA), at: start)
        // Within the 18s in-place wait bound: the bond wait continues in
        // place with the backoff, no reconnect is requested.
        let action = state.record(
            event: .readFailedInsufficientSecurity(characteristic: characteristicA),
            at: start.addingTimeInterval(10)
        )
        #expect(action == .awaitBond(characteristic: characteristicA, delay: 2))
    }

    @Test
    func inPlaceWaitExpiryRequestsReconnect() {
        let start = Date()
        var state = BondProbeState(characteristics: [characteristicA], startDate: start)
        _ = state.record(event: .readFailedInsufficientSecurity(characteristic: characteristicA), at: start)
        // Past the 18s in-place wait bound (but before the 60s deadline):
        // the probe asks for a reconnect instead of awaiting the bond.
        let action = state.record(
            event: .readFailedInsufficientSecurity(characteristic: characteristicA),
            at: start.addingTimeInterval(19)
        )
        #expect(action == .reconnect(delay: 2))
        // A denied reconnect keeps the probe waiting: later
        // insufficient-security reads still request the reconnect (with the
        // backoff) until the deadline fails the probe.
        let again = state.record(
            event: .readFailedInsufficientSecurity(characteristic: characteristicA),
            at: start.addingTimeInterval(20)
        )
        #expect(again == .reconnect(delay: 4))
    }
}
