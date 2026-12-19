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

public enum CommunicatorService: UInt16, Equatable, Sendable {
    case gfdi = 1
    case nfc = 2
    case healthSDK = 3
    case registration = 4
    case connext = 5
    case realtimeHeartRate = 6
    case realtimeSteps = 7
    case realtimeCalories = 8
    case realtimeFloors = 9
    case realtimeIntensity = 10
    case realtimeHrv = 12
    case realtimeStress = 13
    case echo = 15
    case realtimeAccelerometer = 16
    case realtimeSpo2 = 19
    case realtimeBodyBattery = 20
    case realtimeRespiration = 21
    case keepAlive = 22
    case realtimeActiveTime = 26
    case fileTransfer2 = 0x2018
    case fileTransfer4 = 0x4018
    case fileTransfer6 = 0x6018
    case fileTransferA = 0xa018
    case fileTransferC = 0xc018
    case fileTransferE = 0xe018

    public static let fileTransferServices: [CommunicatorService] = [
        .fileTransfer2,
        .fileTransfer4,
        .fileTransfer6,
        .fileTransferA,
        .fileTransferC,
        .fileTransferE,
    ]
}
