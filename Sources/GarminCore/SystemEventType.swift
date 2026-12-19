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

public enum SystemEventType: UInt8, Equatable, Sendable {
    case syncComplete = 0
    case syncFail = 1
    case factoryReset = 2
    case pairStart = 3
    case pairComplete = 4
    case pairFail = 5
    case hostDidEnterForeground = 6
    case hostDidEnterBackground = 7
    case syncReady = 8
    case newDownloadAvailable = 9
    case deviceSoftwareUpdate = 10
    case deviceDisconnect = 11
    case tutorialComplete = 12
    case setupWizardStart = 13
    case setupWizardComplete = 14
    case setupWizardSkipped = 15
    case timeUpdated = 16
    case triggerReboot = 17
}
