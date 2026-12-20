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

/// Parses body battery realtime payloads (service 20): a single raw byte
/// holding the percentage. The value 0x7F means unknown and maps to nil.
public final class RealtimeBodyBatteryCallback: CommunicatorServiceCallback {
    public var onSample: ((RealtimeBodyBatterySample) -> Void)?
    public var onConnected: ((ServiceWriter) -> Void)?
    public var onServiceClosed: (() -> Void)?
    /// Called with the register status when the watch rejects this service.
    public var onRegistrationFailure: ((UInt8) -> Void)?

    public init() {}

    public func onMessage(_ value: [UInt8]) {
        guard let raw = value.first else { return }
        onSample?(RealtimeBodyBatterySample(level: raw == 0x7F ? nil : raw))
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
