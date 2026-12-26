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

import Foundation

// Zero-dependency copies of the FIT profile enums the parsed models use.
// The GarminEntities target declares no dependencies (it cannot import
// FITSwiftSDK), so the SDK profile enums are copied here with identical
// case names and raw values; the GarminCore parsers map SDK-decoded values
// to these copies via `FitX(rawValue:)` at model construction. An SDK value
// with an unknown future raw value maps to nil.

public enum FitSport: UInt8, CaseIterable, Sendable {
    case generic = 0
    case running = 1
    case cycling = 2
    case transition = 3
    case fitnessEquipment = 4
    case swimming = 5
    case basketball = 6
    case soccer = 7
    case tennis = 8
    case americanFootball = 9
    case training = 10
    case walking = 11
    case crossCountrySkiing = 12
    case alpineSkiing = 13
    case snowboarding = 14
    case rowing = 15
    case mountaineering = 16
    case hiking = 17
    case multisport = 18
    case paddling = 19
    case flying = 20
    case eBiking = 21
    case motorcycling = 22
    case boating = 23
    case driving = 24
    case golf = 25
    case hangGliding = 26
    case horsebackRiding = 27
    case hunting = 28
    case fishing = 29
    case inlineSkating = 30
    case rockClimbing = 31
    case sailing = 32
    case iceSkating = 33
    case skyDiving = 34
    case snowshoeing = 35
    case snowmobiling = 36
    case standUpPaddleboarding = 37
    case surfing = 38
    case wakeboarding = 39
    case waterSkiing = 40
    case kayaking = 41
    case rafting = 42
    case windsurfing = 43
    case kitesurfing = 44
    case tactical = 45
    case jumpmaster = 46
    case boxing = 47
    case floorClimbing = 48
    case baseball = 49
    case diving = 53
    case shooting = 56
    case winterSport = 58
    case grinding = 59
    case hiit = 62
    case videoGaming = 63
    case racket = 64
    case wheelchairPushWalk = 65
    case wheelchairPushRun = 66
    case meditation = 67
    case paraSport = 68
    case discGolf = 69
    case teamSport = 70
    case cricket = 71
    case rugby = 72
    case hockey = 73
    case lacrosse = 74
    case volleyball = 75
    case waterTubing = 76
    case wakesurfing = 77
    case waterSport = 78
    case archery = 79
    case mixedMartialArts = 80
    case motorSports = 81
    case snorkeling = 82
    case dance = 83
    case jumpRope = 84
    case poolApnea = 85
    case mobility = 86
    case geocaching = 87
    case canoeing = 88
    case all = 254
    case invalid = 0xFF
}

public enum FitSubSport: UInt8, CaseIterable, Sendable {
    case generic = 0
    case treadmill = 1
    case street = 2
    case trail = 3
    case track = 4
    case spin = 5
    case indoorCycling = 6
    case road = 7
    case mountain = 8
    case downhill = 9
    case recumbent = 10
    case cyclocross = 11
    case handCycling = 12
    case trackCycling = 13
    case indoorRowing = 14
    case elliptical = 15
    case stairClimbing = 16
    case lapSwimming = 17
    case openWater = 18
    case flexibilityTraining = 19
    case strengthTraining = 20
    case warmUp = 21
    case match = 22
    case exercise = 23
    case challenge = 24
    case indoorSkiing = 25
    case cardioTraining = 26
    case indoorWalking = 27
    case eBikeFitness = 28
    case bmx = 29
    case casualWalking = 30
    case speedWalking = 31
    case bikeToRunTransition = 32
    case runToBikeTransition = 33
    case swimToBikeTransition = 34
    case atv = 35
    case motocross = 36
    case backcountry = 37
    case resort = 38
    case rcDrone = 39
    case wingsuit = 40
    case whitewater = 41
    case skateSkiing = 42
    case yoga = 43
    case pilates = 44
    case indoorRunning = 45
    case gravelCycling = 46
    case eBikeMountain = 47
    case commuting = 48
    case mixedSurface = 49
    case navigate = 50
    case trackMe = 51
    case map = 52
    case singleGasDiving = 53
    case multiGasDiving = 54
    case gaugeDiving = 55
    case apneaDiving = 56
    case apneaHunting = 57
    case virtualActivity = 58
    case obstacle = 59
    case breathing = 62
    case ccrDiving = 63
    case sailRace = 65
    case expedition = 66
    case ultra = 67
    case indoorClimbing = 68
    case bouldering = 69
    case hiit = 70
    case indoorGrinding = 71
    case huntingWithDogs = 72
    case amrap = 73
    case emom = 74
    case tabata = 75
    case esport = 77
    case triathlon = 78
    case duathlon = 79
    case brick = 80
    case swimRun = 81
    case adventureRace = 82
    case truckerWorkout = 83
    case pickleball = 84
    case padel = 85
    case indoorWheelchairWalk = 86
    case indoorWheelchairRun = 87
    case indoorHandCycling = 88
    case field = 90
    case ice = 91
    case ultimate = 92
    case platform = 93
    case squash = 94
    case badminton = 95
    case racquetball = 96
    case tableTennis = 97
    case overland = 98
    case trollingMotor = 99
    case flyCanopy = 110
    case flyParaglide = 111
    case flyParamotor = 112
    case flyPressurized = 113
    case flyNavigate = 114
    case flyTimer = 115
    case flyAltimeter = 116
    case flyWx = 117
    case flyVfr = 118
    case flyIfr = 119
    case dynamicApnea = 121
    case enduro = 123
    case rucking = 124
    case rally = 125
    case poolTriathlon = 126
    case eBikeEnduro = 127
    case station = 147
    case all = 254
    case invalid = 0xFF
}

public enum FitEvent: UInt8, CaseIterable, Sendable {
    case timer = 0
    case workout = 3
    case workoutStep = 4
    case powerDown = 5
    case powerUp = 6
    case offCourse = 7
    case session = 8
    case lap = 9
    case coursePoint = 10
    case battery = 11
    case virtualPartnerPace = 12
    case hrHighAlert = 13
    case hrLowAlert = 14
    case speedHighAlert = 15
    case speedLowAlert = 16
    case cadHighAlert = 17
    case cadLowAlert = 18
    case powerHighAlert = 19
    case powerLowAlert = 20
    case recoveryHr = 21
    case batteryLow = 22
    case timeDurationAlert = 23
    case distanceDurationAlert = 24
    case calorieDurationAlert = 25
    case activity = 26
    case fitnessEquipment = 27
    case length = 28
    case userMarker = 32
    case sportPoint = 33
    case calibration = 36
    case frontGearChange = 42
    case rearGearChange = 43
    case riderPositionChange = 44
    case elevHighAlert = 45
    case elevLowAlert = 46
    case commTimeout = 47
    case autoActivityDetect = 54
    case diveAlert = 56
    case diveGasSwitched = 57
    case tankPressureReserve = 71
    case tankPressureCritical = 72
    case tankLost = 73
    case radarThreatAlert = 75
    case tankBatteryLow = 76
    case tankPodConnected = 81
    case tankPodDisconnected = 82
    case invalid = 0xFF
}

public enum FitEventType: UInt8, CaseIterable, Sendable {
    case start = 0
    case stop = 1
    case consecutiveDepreciated = 2
    case marker = 3
    case stopAll = 4
    case beginDepreciated = 5
    case endDepreciated = 6
    case endAllDepreciated = 7
    case stopDisable = 8
    case stopDisableAll = 9
    case invalid = 0xFF
}

public enum FitGoalRecurrence: UInt8, CaseIterable, Sendable {
    case off = 0
    case daily = 1
    case weekly = 2
    case monthly = 3
    case yearly = 4
    case custom = 5
    case invalid = 0xFF
}

public enum FitGoal: UInt8, CaseIterable, Sendable {
    case time = 0
    case distance = 1
    case calories = 2
    case frequency = 3
    case steps = 4
    case ascent = 5
    case activeMinutes = 6
    case invalid = 0xFF
}

public enum FitGender: UInt8, CaseIterable, Sendable {
    case female = 0
    case male = 1
    case invalid = 0xFF
}

public enum FitSpo2MeasurementType: UInt8, CaseIterable, Sendable {
    case offWrist = 0
    case spotCheck = 1
    case continuousCheck = 2
    case periodic = 3
    case invalid = 0xFF
}

public enum FitSleepDisruptionSeverity: UInt8, CaseIterable, Sendable {
    case none = 0
    case low = 1
    case medium = 2
    case high = 3
    case invalid = 0xFF
}

public enum FitMaxMetCategory: UInt8, CaseIterable, Sendable {
    case generic = 0
    case cycling = 1
    case invalid = 0xFF
}

/// The training status of a `load_history` record, ported from Gadgetbridge's
/// `model/TrainingStatus.kt`. `paused` (-1) is synthesized by the parser for
/// the paused record (status absent, field 9 present) and is never read from
/// a file; file raw values 0...8 map via `rawValue`, and an unknown raw value
/// maps to nil instead of leaking through as a raw integer.
public enum FitTrainingStatus: Int, CaseIterable, Sendable {
    case paused = -1
    case noStatus = 0
    case detraining = 1
    case unproductive = 2
    case overreaching = 3
    case maintaining = 4
    case recovery = 5
    case peaking = 6
    case productive = 7
    case strained = 8
}
