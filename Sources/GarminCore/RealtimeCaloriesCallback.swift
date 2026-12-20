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

/// Parses calories realtime payloads (service 8): little-endian u32 total
/// calories at offset 0 and u32 active calories at offset 4. Both are
/// absolute values.
public final class RealtimeCaloriesCallback: CommunicatorServiceCallback {
    public var onSample: ((RealtimeCaloriesSample) -> Void)?
    public var onConnected: ((ServiceWriter) -> Void)?
    public var onServiceClosed: (() -> Void)?
    /// Called with the register status when the watch rejects this service.
    public var onRegistrationFailure: ((UInt8) -> Void)?

    public init() {}

    public func onMessage(_ value: [UInt8]) {
        var reader = MessageReader(value)
        guard let total = try? reader.readInt(), let active = try? reader.readInt() else { return }
        onSample?(RealtimeCaloriesSample(totalCalories: total, activeCalories: active))
    }

    public func onConnect(_ writer: ServiceWriter) {
        onConnected?(writer)
    }

    public func onClose() {
        onServiceClosed?()
    }

    public func onRegistrationFailed(status: UInt8) {
        onRegistrationFailure?(status)
    }
}
