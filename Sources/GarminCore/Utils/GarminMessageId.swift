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

public enum GarminMessageId: UInt16, CaseIterable, Sendable {
    case response = 5000
    case downloadRequest = 5002
    case uploadRequest = 5003
    case fileTransferData = 5004
    case createFile = 5005
    case deleteFile = 5006
    case filter = 5007
    case setFileFlag = 5008
    case fileAvailable = 5009
    case fitDefinition = 5011
    case fitData = 5012
    case weatherRequest = 5014
    case weatherAlert = 5015
    case liveTrackTrackingRequest = 5016
    case ephemerisDataRequest = 5019
    case ephemerisData = 5020
    case cancelFileTransfer = 5022
    case batteryStatus = 5023
    case deviceInformation = 5024
    case liveTrackStopTracking = 5025
    case deviceSettings = 5026
    case queuedDownload = 5027
    case ephemerisEpoRequest = 5028
    case ephemerisEpoData = 5029
    case systemEvent = 5030
    case supportedFileTypesRequest = 5031
    case notificationUpdate = 5033
    case notificationControl = 5034
    case notificationData = 5035
    case notificationSubscription = 5036
    case synchronization = 5037
    case findMyPhoneRequest = 5039
    case findMyPhoneCancel = 5040
    case musicControl = 5041
    case musicControlCapabilities = 5042
    case protobufRequest = 5043
    case protobufResponse = 5044
    case cancelProtobuf = 5045
    case liveTrackAutoStart = 5046
    case liveTrackAutoStartCancel = 5047
    case liveTrackAutoStartFailure = 5048
    case musicControlEntityUpdate = 5049
    case configuration = 5050
    case currentTimeRequest = 5052
    case compressedFileData = 5054
    case vectorPedalsPairing = 5055
    case vectorSensorPairing = 5056
    case coinRequest = 5060
    case choreRequest = 5061
    case timerRequest = 5062
    case activeTimeRequest = 5063
    case graphicSet = 5064
    case graphicQuery = 5065
    case setGameLevel = 5066
    case authNegotiation = 5101
    case ltkReconnect = 5102
    case stkBeginGeneration = 5103
    case confirmNumber = 5104
    case stkRandomNumber = 5105
    case stkGenerationStatus = 5106
    case ltkKeyDistribution = 5107
    case sessionSkdDistribution = 5108
    case sessionKeyVerification = 5109
    case passkeyRedisplay = 5110
    case secureSession = 5111
    case outOfBandPasskeyData = 5112
}
