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

/// Ordered chain of ``MessageHandler``s, the port of the `messageHandlers`
/// list in Gadgetbridge's `GarminSupport`: every incoming message is offered
/// to each handler in registration order and the first non-nil follow-up
/// message wins. Handlers that do not elaborate the message return nil and
/// the chain moves on to the next one.
public final class MessageHandlerChain {
    private var handlers: [MessageHandler] = []

    public init() {}

    public func register(_ handler: MessageHandler) {
        handlers.append(handler)
    }

    public func unregister(_ handler: MessageHandler) {
        handlers.removeAll { $0 === handler }
    }

    @discardableResult
    public func handle(_ message: GFDIMessage) -> GFDIMessage? {
        for handler in handlers {
            if let followup = handler.handle(message) {
                return followup
            }
        }
        return nil
    }
}
