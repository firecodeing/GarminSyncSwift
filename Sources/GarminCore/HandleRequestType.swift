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

public enum HandleRequestType: UInt8, Equatable, Sendable {
    case registerMLReq = 0
    case registerMLResp = 1
    case closeHandleReq = 2
    case closeHandleResp = 3
    case unkHandle = 4
    case closeAllReq = 5
    case closeAllResp = 6
    case unkReq = 7
    case unkResp = 8
}
