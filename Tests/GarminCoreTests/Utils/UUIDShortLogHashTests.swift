/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios.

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

@Suite
struct UUIDShortLogHashTests {
    /// Locked expected values: FNV-1a 64-bit over the canonical uppercase
    /// `uuidString`, reduced to the low 32 bits. An accidental change to the
    /// algorithm (seed, prime, or truncation) must fail here.
    @Test
    func knownIdentifierHashesToLockedValue() {
        let identifier = UUID(uuidString: "123E4567-E89B-12D3-A456-426614174000")
        #expect(identifier?.shortLogHash == "536a511f")
    }

    @Test
    func secondKnownIdentifierHashesToLockedValue() {
        let identifier = UUID(uuidString: "00000000-0000-0000-0000-000000000001")
        #expect(identifier?.shortLogHash == "18f2983e")
    }

    /// The hash must not depend on Swift's per-launch seeded `Hasher`: the
    /// same identifier has to produce the same value for every instance and
    /// every call, so log lines stay correlatable across app launches.
    @Test
    func hashIsStableAcrossInstancesAndCalls() {
        let string = "0A2B3C4D-5E6F-7081-9203-A4B5C6D7E8F9"
        let first = UUID(uuidString: string)?.shortLogHash
        for _ in 0 ..< 10 {
            let again = UUID(uuidString: string)?.shortLogHash
            #expect(again == first)
        }
    }

    @Test
    func distinctIdentifiersProduceDistinctHashes() {
        let first = UUID(uuidString: "123E4567-E89B-12D3-A456-426614174000")?.shortLogHash
        let second = UUID(uuidString: "0A2B3C4D-5E6F-7081-9203-A4B5C6D7E8F9")?.shortLogHash
        #expect(first != second)
        #expect(first == "536a511f")
        #expect(second == "2fd149fc")
    }

    /// The logged form is exactly 8 lowercase hex characters, so every call
    /// site renders the same compact shape (e.g. `id=3fa9c2e1`).
    @Test
    func hashIsEightLowercaseHexDigits() {
        let hash = UUID().shortLogHash
        #expect(hash.count == 8)
        #expect(hash.allSatisfy { $0.isHexDigit })
        #expect(hash == hash.lowercased())
    }
}
