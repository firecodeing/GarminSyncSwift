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

public final class MlServiceWriter: ServiceWriter {
    public let handle: UInt8

    private let transport: CommunicatorTransport
    private let closeRequest: () -> Void

    init(transport: CommunicatorTransport, handle: UInt8, closeRequest: @escaping () -> Void) {
        self.transport = transport
        self.handle = handle
        self.closeRequest = closeRequest
    }

    public func write(_ value: [UInt8]) {
        var packet: [UInt8] = [handle]
        packet.append(contentsOf: value)
        transport.write(packet)
    }

    public func close() {
        closeRequest()
    }
}
