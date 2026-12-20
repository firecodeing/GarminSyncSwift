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

/// Parses floors realtime payloads (service 9): little-endian u16 ascended
/// at offset 0, u16 descended at offset 2 and u16 ascend target at offset 4.
/// All values are absolute.
public final class RealtimeFloorsCallback: CommunicatorServiceCallback {
    public var onSample: ((RealtimeFloorsSample) -> Void)?
    public var onConnected: ((ServiceWriter) -> Void)?
    public var onServiceClosed: (() -> Void)?
    /// Called with the register status when the watch rejects this service.
    public var onRegistrationFailure: ((UInt8) -> Void)?

    public init() {}

    public func onMessage(_ value: [UInt8]) {
        var reader = MessageReader(value)
        guard
            let ascended = try? reader.readShort(),
            let descended = try? reader.readShort(),
            let ascendTarget = try? reader.readShort() else { return }
        onSample?(RealtimeFloorsSample(ascended: ascended, descended: descended, ascendTarget: ascendTarget))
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
