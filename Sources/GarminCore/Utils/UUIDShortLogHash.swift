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

extension UUID {
    /// Stable short hash of the identifier, for debug log output.
    ///
    /// Device identifiers are privacy-sensitive and must not appear in raw
    /// form in log lines; interpolating this instead keeps logs correlatable
    /// (the same watch always produces the same hash) without leaking the
    /// identifier. Deliberately not `Hasher`, whose per-launch random seed
    /// would change the value between app runs.
    ///
    /// FNV-1a over the canonical `uuidString` UTF-8 bytes, reduced to its low
    /// 32 bits and formatted as 8 lowercase hex digits (e.g. `3fa9c2e1`).
    public var shortLogHash: String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in uuidString.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x1_0000_0001_b3
        }
        return String(format: "%08x", UInt32(truncatingIfNeeded: hash))
    }
}
