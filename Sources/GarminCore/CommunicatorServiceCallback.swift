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

// sourcery: AutoMockable
public protocol CommunicatorServiceCallback: AnyObject {
    func onMessage(_ value: [UInt8])
    func onConnect(_ writer: ServiceWriter)
    func onClose()
    /// Called when the watch rejects the service registration with a non-zero
    /// status. The default does nothing; conformers that park a callback
    /// awaiting registration can override it to learn the rejection.
    func onRegistrationFailed(status: UInt8)
}

extension CommunicatorServiceCallback {
    public func onConnect(_ writer: ServiceWriter) {}
    public func onClose() {}
    public func onRegistrationFailed(status: UInt8) {}
}
