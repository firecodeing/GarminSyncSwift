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

/// ``PairingRetryState`` is Foundation-only and CoreBluetooth-free by design,
/// so these tests deliberately do not gate on `canImport(CoreBluetooth)`.
@Suite("Pairing retry state")
struct PairingRetryStateTests {
    @Test
    func insufficientSecuritySchedulesFirstRetryAfterOneSecond() {
        var state = PairingRetryState()
        let operation = PairingRetryOperation.closeAllServicesWrite
        let action = state.record(operation: operation, outcome: .insufficientSecurity)
        #expect(action == .retry(operation: operation, delay: 1))
    }

    @Test
    func backoffEscalatesAcrossAttempts() {
        var state = PairingRetryState()
        let operation = PairingRetryOperation.closeAllServicesWrite
        let first = state.record(operation: operation, outcome: .insufficientSecurity)
        let second = state.record(operation: operation, outcome: .insufficientSecurity)
        let third = state.record(operation: operation, outcome: .insufficientSecurity)
        #expect(first == .retry(operation: operation, delay: 1))
        #expect(second == .retry(operation: operation, delay: 2))
        #expect(third == .retry(operation: operation, delay: 4))
    }

    @Test
    func thirdFailureExhaustsRetryBudget() {
        // A budget of two retries: the third failure exhausts it.
        var state = PairingRetryState(maxAttempts: 2)
        let operation = PairingRetryOperation.closeAllServicesWrite
        _ = state.record(operation: operation, outcome: .insufficientSecurity)
        _ = state.record(operation: operation, outcome: .insufficientSecurity)
        let action = state.record(operation: operation, outcome: .insufficientSecurity)
        guard case .failed(let reason) = action else {
            Issue.record("expected .failed, got \(action)")
            return
        }
        #expect(reason.contains("budget"))
        // Once the budget is exhausted, further callbacks are ignored.
        let late = state.record(operation: operation, outcome: .insufficientSecurity)
        #expect(late == .ignored)
    }

    @Test
    func successOnRetryCompletesOperation() {
        var state = PairingRetryState()
        let operation = PairingRetryOperation.closeAllServicesWrite
        _ = state.record(operation: operation, outcome: .insufficientSecurity)
        let completed = state.record(operation: operation, outcome: .success)
        #expect(completed == .completed)
        // The operation is settled: later callbacks are ignored.
        let late = state.record(operation: operation, outcome: .insufficientSecurity)
        #expect(late == .ignored)
    }

    @Test
    func duplicateSuccessAfterCompletionIsIgnored() {
        var state = PairingRetryState()
        let operation = PairingRetryOperation.notifications(characteristic: UUID())
        let first = state.record(operation: operation, outcome: .success)
        let duplicate = state.record(operation: operation, outcome: .success)
        let lateFailure = state.record(operation: operation, outcome: .insufficientSecurity)
        #expect(first == .completed)
        #expect(duplicate == .ignored)
        #expect(lateFailure == .ignored)
    }

    @Test
    func deadlineExpiryFailsPendingRetry() {
        let start = Date()
        var state = PairingRetryState(startDate: start)
        let operation = PairingRetryOperation.closeAllServicesWrite
        let scheduled = state.record(operation: operation, outcome: .insufficientSecurity, at: start)
        #expect(scheduled == .retry(operation: operation, delay: 1))
        // The pending retry's callback arrives past the 60s deadline.
        let expired = state.record(
            operation: operation,
            outcome: .insufficientSecurity,
            at: start.addingTimeInterval(61)
        )
        #expect(expired == .deadlineExceeded)
        // The operation is settled now: later callbacks are ignored.
        let late = state.record(operation: operation, outcome: .success, at: start.addingTimeInterval(62))
        #expect(late == .ignored)
    }

    @Test
    func operationsAreTrackedIndependently() {
        var state = PairingRetryState()
        let notifyOperation = PairingRetryOperation.notifications(characteristic: UUID())
        let writeOperation = PairingRetryOperation.closeAllServicesWrite
        let notifyFirst = state.record(operation: notifyOperation, outcome: .insufficientSecurity)
        // The write operation's budget is untouched by the notify failures.
        let writeFirst = state.record(operation: writeOperation, outcome: .insufficientSecurity)
        let notifySecond = state.record(operation: notifyOperation, outcome: .insufficientSecurity)
        let writeCompleted = state.record(operation: writeOperation, outcome: .success)
        let notifyThird = state.record(operation: notifyOperation, outcome: .insufficientSecurity)
        #expect(notifyFirst == .retry(operation: notifyOperation, delay: 1))
        #expect(writeFirst == .retry(operation: writeOperation, delay: 1))
        #expect(notifySecond == .retry(operation: notifyOperation, delay: 2))
        #expect(writeCompleted == .completed)
        #expect(notifyThird == .retry(operation: notifyOperation, delay: 4))
    }
}
