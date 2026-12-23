/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Testing
@testable import GarminCore

@Suite("Max write chunk")
struct MaxWriteChunkTests {
    @Test
    func minimumMTUYieldsTwenty() {
        #expect(MaxWriteChunk.calculate(fromMTU: 23) == 20)
    }

    @Test
    func smallMTUIsClampedToMinimum() {
        #expect(MaxWriteChunk.calculate(fromMTU: 10) == 20)
    }

    @Test
    func androidNegotiatedMTUYields512() {
        #expect(MaxWriteChunk.calculate(fromMTU: 515) == 512)
    }

    @Test
    func largeMTUIsClampedTo512() {
        #expect(MaxWriteChunk.calculate(fromMTU: 1000) == 512)
    }

    @Test
    func typicalMTUValues() {
        #expect(MaxWriteChunk.calculate(fromMTU: 24) == 21)
        #expect(MaxWriteChunk.calculate(fromMTU: 185) == 182)
        #expect(MaxWriteChunk.calculate(fromMTU: 517) == 512)
    }
}
