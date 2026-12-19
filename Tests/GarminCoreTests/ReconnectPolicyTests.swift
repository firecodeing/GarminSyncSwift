/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import Testing
@testable import GarminCore

@Suite("Reconnect policy")
struct ReconnectPolicyTests {
    @Test
    func firstReconnectIsImmediate() {
        var policy = ReconnectPolicy()
        #expect(policy.nextDelay() == 0)
        #expect(policy.failedAttempts == 1)
    }

    @Test
    func backoffStartsAtInitialDelayAndDoubles() {
        var policy = ReconnectPolicy(initialDelay: 2.0, maxDelay: 64.0)
        _ = policy.nextDelay()
        #expect(policy.nextDelay() == 2)
        #expect(policy.nextDelay() == 4)
        #expect(policy.nextDelay() == 8)
        #expect(policy.nextDelay() == 16)
        #expect(policy.nextDelay() == 32)
        #expect(policy.nextDelay() == 64)
    }

    @Test
    func backoffStopsAtMaximumDelay() {
        var policy = ReconnectPolicy(initialDelay: 2.0, maxDelay: 64.0)
        for _ in 0..<20 {
            _ = policy.nextDelay()
        }
        #expect(policy.nextDelay() == 64)
    }

    @Test
    func resetRestartsTheBackoffSequence() {
        var policy = ReconnectPolicy(initialDelay: 2.0, maxDelay: 64.0)
        _ = policy.nextDelay()
        _ = policy.nextDelay()
        _ = policy.nextDelay()
        #expect(policy.failedAttempts == 3)
        policy.reset()
        #expect(policy.failedAttempts == 0)
        #expect(policy.nextDelay() == 0)
    }

    @Test
    func defaultDelaysMatchGadgetbridgeCoordinator() {
        let policy = ReconnectPolicy()
        #expect(policy.initialDelay == 2.0)
        #expect(policy.maxDelay == 64.0)
    }

    @Test
    func maxDelayNeverDropsBelowInitialDelay() {
        let policy = ReconnectPolicy(initialDelay: 8.0, maxDelay: 4.0)
        #expect(policy.maxDelay == 8.0)
    }
}
