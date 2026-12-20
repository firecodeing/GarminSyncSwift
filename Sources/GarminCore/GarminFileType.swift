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

public enum GarminFileType: Equatable, Sendable {
    case directory
    case unknown_1_0
    case deviceXml
    case device1
    case settings
    case sports
    case activity
    case workouts
    case courses
    case schedules
    case location
    case weight
    case totals
    case goals
    case map
    case debug
    case bloodPressure
    case monitorA
    case fitType16
    case fitType17
    case fitType18
    case fitType19
    case summary
    case glucose
    case trackingRecords
    case trackingEvents
    case fitType24
    case vector
    case fitType26
    case fitType27
    case monitorDaily
    case records
    case alert
    case unknown31
    case monitor
    case mltSport
    case segments
    case segmentList
    case golf
    case clubs
    case score
    case adjustments
    case hmd
    case changelog
    case fitType42
    case fitType43
    case metrics
    case batSwing
    case roster
    case divePlan
    case hsaData
    case sleep
    case software
    case challengeResult
    case userBehaviorLog
    case chronoRound
    case chronoShot
    case chronoScorecard
    case paceBands
    case sportsBackup
    case device58
    case muscleMap
    case runningTrack
    case ecg
    case benchmark
    case powerGuidance
    case fitType64
    case calendar
    case fitType66
    case fitType67
    case hrvStatus
    case hsa
    case comAct
    case fbtBackup
    case skinTemp
    case fbtPtdBackup
    case fitType75
    case fitType76
    case schedule
    case fitType78
    case slpDisr
    case fitType80
    case fitType81
    case areaCourses
    case fitType83
    case fitType85
    case fitType86
    case gear
    case fitType88
    case fitType89
    case fitType90
    case fitType91
    case fitType92
    case fitType93
    case fitType94
    case fitType95
    case fitType96
    case fitType97
    case fitType98
    case fitType99
    case downloadCourse
    case unknown255_008
    case prg
    case unknown255_020
    case unknown255_022
    case errorShutdownReports
    case iqErrorReports
    case golfScorecard
    case ulfLogs
    case kpi

    public var dataType: UInt8 {
        switch self {
        case .directory: 0
        case .unknown_1_0: 1
        case .deviceXml: 8
        default: isFitFile ? 128 : 255
        }
    }

    public var subType: UInt8 {
        switch self {
        case .directory: 0
        case .unknown_1_0: 0
        case .deviceXml: 255
        case .device1: 1
        case .settings: 2
        case .sports: 3
        case .activity: 4
        case .workouts: 5
        case .courses: 6
        case .schedules: 7
        case .location: 8
        case .weight: 9
        case .totals: 10
        case .goals: 11
        case .map: 12
        case .debug: 13
        case .bloodPressure: 14
        case .monitorA: 15
        case .fitType16: 16
        case .fitType17: 17
        case .fitType18: 18
        case .fitType19: 19
        case .summary: 20
        case .glucose: 21
        case .trackingRecords: 22
        case .trackingEvents: 23
        case .fitType24: 24
        case .vector: 25
        case .fitType26: 26
        case .fitType27: 27
        case .monitorDaily: 28
        case .records: 29
        case .alert: 30
        case .unknown31: 31
        case .monitor: 32
        case .mltSport: 33
        case .segments: 34
        case .segmentList: 35
        case .golf: 36
        case .clubs: 37
        case .score: 38
        case .adjustments: 39
        case .hmd: 40
        case .changelog: 41
        case .fitType42: 42
        case .fitType43: 43
        case .metrics: 44
        case .batSwing: 45
        case .roster: 46
        case .divePlan: 47
        case .hsaData: 48
        case .sleep: 49
        case .software: 50
        case .challengeResult: 51
        case .userBehaviorLog: 52
        case .chronoRound: 53
        case .chronoShot: 54
        case .chronoScorecard: 55
        case .paceBands: 56
        case .sportsBackup: 57
        case .device58: 58
        case .muscleMap: 59
        case .runningTrack: 60
        case .ecg: 61
        case .benchmark: 62
        case .powerGuidance: 63
        case .fitType64: 64
        case .calendar: 65
        case .fitType66: 66
        case .fitType67: 67
        case .hrvStatus: 68
        case .hsa: 70
        case .comAct: 71
        case .fbtBackup: 72
        case .skinTemp: 73
        case .fbtPtdBackup: 74
        case .fitType75: 75
        case .fitType76: 76
        case .schedule: 77
        case .fitType78: 78
        case .slpDisr: 79
        case .fitType80: 80
        case .fitType81: 81
        case .areaCourses: 82
        case .fitType83: 83
        case .fitType85: 85
        case .fitType86: 86
        case .gear: 87
        case .fitType88: 88
        case .fitType89: 89
        case .fitType90: 90
        case .fitType91: 91
        case .fitType92: 92
        case .fitType93: 93
        case .fitType94: 94
        case .fitType95: 95
        case .fitType96: 96
        case .fitType97: 97
        case .fitType98: 98
        case .fitType99: 99
        case .downloadCourse: 4
        case .unknown255_008: 8
        case .prg: 17
        case .unknown255_020: 20
        case .unknown255_022: 22
        case .errorShutdownReports: 245
        case .iqErrorReports: 244
        case .golfScorecard: 246
        case .ulfLogs: 247
        case .kpi: 248
        }
    }

    public var isFitFile: Bool {
        switch self {
        case .directory, .unknown_1_0, .deviceXml:
            return false
        case .downloadCourse, .unknown255_008, .prg, .unknown255_020,
             .unknown255_022, .errorShutdownReports, .iqErrorReports,
             .golfScorecard, .ulfLogs, .kpi:
            return false
        default:
            return true
        }
    }

    public var pull: Bool {
        switch self {
        case .activity, .weight, .monitorA, .monitorDaily, .monitor,
             .segmentList, .score, .changelog, .metrics, .userBehaviorLog,
             .sportsBackup, .device58, .ecg, .fitType66, .hrvStatus, .hsa,
             .comAct, .fbtBackup, .skinTemp, .fbtPtdBackup, .schedule,
             .slpDisr, .areaCourses, .errorShutdownReports, .iqErrorReports,
             .golfScorecard, .ulfLogs, .kpi:
            return true
        default:
            return false
        }
    }

    public var name: String {
        switch self {
        case .directory: "DIRECTORY"
        case .unknown_1_0: "UNKNOWN_1_0"
        case .deviceXml: "DEVICE_XML"
        case .device1: "DEVICE_1"
        case .settings: "SETTINGS"
        case .sports: "SPORTS"
        case .activity: "ACTIVITY"
        case .workouts: "WORKOUTS"
        case .courses: "COURSES"
        case .schedules: "SCHEDULES"
        case .location: "LOCATION"
        case .weight: "WEIGHT"
        case .totals: "TOTALS"
        case .goals: "GOALS"
        case .map: "MAP"
        case .debug: "DEBUG"
        case .bloodPressure: "BLOOD_PRESSURE"
        case .monitorA: "MONITOR_A"
        case .fitType16: "FIT_TYPE_16"
        case .fitType17: "FIT_TYPE_17"
        case .fitType18: "FIT_TYPE_18"
        case .fitType19: "FIT_TYPE_19"
        case .summary: "SUMMARY"
        case .glucose: "GLUCOSE"
        case .trackingRecords: "TRACKING_RECORDS"
        case .trackingEvents: "TRACKING_EVENTS"
        case .fitType24: "FIT_TYPE_24"
        case .vector: "VECTOR"
        case .fitType26: "FIT_TYPE_26"
        case .fitType27: "FIT_TYPE_27"
        case .monitorDaily: "MONITOR_DAILY"
        case .records: "RECORDS"
        case .alert: "ALERT"
        case .unknown31: "UNKNOWN_31"
        case .monitor: "MONITOR"
        case .mltSport: "MLT_SPORT"
        case .segments: "SEGMENTS"
        case .segmentList: "SEGMENT_LIST"
        case .golf: "GOLF"
        case .clubs: "CLUBS"
        case .score: "SCORE"
        case .adjustments: "ADJUSTMENTS"
        case .hmd: "HMD"
        case .changelog: "CHANGELOG"
        case .fitType42: "FIT_TYPE_42"
        case .fitType43: "FIT_TYPE_43"
        case .metrics: "METRICS"
        case .batSwing: "BAT_SWING"
        case .roster: "ROSTER"
        case .divePlan: "DIVE_PLAN"
        case .hsaData: "HSA_DATA"
        case .sleep: "SLEEP"
        case .software: "SOFTWARE"
        case .challengeResult: "CHALLENGE_RESULT"
        case .userBehaviorLog: "USER_BEHAVIOR_LOG"
        case .chronoRound: "CHRONO_ROUND"
        case .chronoShot: "CHRONO_SHOT"
        case .chronoScorecard: "CHRONO_SCORECARD"
        case .paceBands: "PACE_BANDS"
        case .sportsBackup: "SPORTS_BACKUP"
        case .device58: "DEVICE_58"
        case .muscleMap: "MUSCLE_MAP"
        case .runningTrack: "RUNNING_TRACK"
        case .ecg: "ECG"
        case .benchmark: "BENCHMARK"
        case .powerGuidance: "POWER_GUIDANCE"
        case .fitType64: "FIT_TYPE_64"
        case .calendar: "CALENDAR"
        case .fitType66: "FIT_TYPE_66"
        case .fitType67: "FIT_TYPE_67"
        case .hrvStatus: "HRV_STATUS"
        case .hsa: "HSA"
        case .comAct: "COM_ACT"
        case .fbtBackup: "FBT_BACKUP"
        case .skinTemp: "SKIN_TEMP"
        case .fbtPtdBackup: "FBT_PTD_BACKUP"
        case .fitType75: "FIT_TYPE_75"
        case .fitType76: "FIT_TYPE_76"
        case .schedule: "SCHEDULE"
        case .fitType78: "FIT_TYPE_78"
        case .slpDisr: "SLP_DISR"
        case .fitType80: "FIT_TYPE_80"
        case .fitType81: "FIT_TYPE_81"
        case .areaCourses: "AREA_COURSES"
        case .fitType83: "FIT_TYPE_83"
        case .fitType85: "FIT_TYPE_85"
        case .fitType86: "FIT_TYPE_86"
        case .gear: "GEAR"
        case .fitType88: "FIT_TYPE_88"
        case .fitType89: "FIT_TYPE_89"
        case .fitType90: "FIT_TYPE_90"
        case .fitType91: "FIT_TYPE_91"
        case .fitType92: "FIT_TYPE_92"
        case .fitType93: "FIT_TYPE_93"
        case .fitType94: "FIT_TYPE_94"
        case .fitType95: "FIT_TYPE_95"
        case .fitType96: "FIT_TYPE_96"
        case .fitType97: "FIT_TYPE_97"
        case .fitType98: "FIT_TYPE_98"
        case .fitType99: "FIT_TYPE_99"
        case .downloadCourse: "DOWNLOAD_COURSE"
        case .unknown255_008: "UNKNOWN_255_008"
        case .prg: "PRG"
        case .unknown255_020: "UNKNOWN_255_020"
        case .unknown255_022: "UNKNOWN_255_022"
        case .errorShutdownReports: "ERROR_SHUTDOWN_REPORTS"
        case .iqErrorReports: "IQ_ERROR_REPORTS"
        case .golfScorecard: "GOLF_SCORECARD"
        case .ulfLogs: "ULF_LOGS"
        case .kpi: "KPI"
        }
    }

    public var displayName: String {
        switch self {
        case .directory: "Directory"
        case .unknown_1_0: "Unknown"
        case .deviceXml: "Device XML"
        case .device1: "Device"
        case .settings: "Settings"
        case .sports: "Sports"
        case .activity: "Activity"
        case .workouts: "Workouts"
        case .courses: "Courses"
        case .schedules: "Schedules"
        case .location: "Location"
        case .weight: "Weight"
        case .totals: "Totals"
        case .goals: "Goals"
        case .map: "Map"
        case .debug: "Debug"
        case .bloodPressure: "Blood Pressure"
        case .monitorA: "Monitor A"
        case .fitType16: "Type 16"
        case .fitType17: "Type 17"
        case .fitType18: "Type 18"
        case .fitType19: "Type 19"
        case .summary: "Summary"
        case .glucose: "Glucose"
        case .trackingRecords: "Tracking Records"
        case .trackingEvents: "Tracking Events"
        case .fitType24: "Type 24"
        case .vector: "Vector"
        case .fitType26: "Type 26"
        case .fitType27: "Type 27"
        case .monitorDaily: "Monitor Daily"
        case .records: "Records"
        case .alert: "Alert"
        case .unknown31: "Unknown 31"
        case .monitor: "Monitor"
        case .mltSport: "MLT Sport"
        case .segments: "Segments"
        case .segmentList: "Segment List"
        case .golf: "Golf"
        case .clubs: "Clubs"
        case .score: "Score"
        case .adjustments: "Adjustments"
        case .hmd: "HMD"
        case .changelog: "Changelog"
        case .fitType42: "Type 42"
        case .fitType43: "Type 43"
        case .metrics: "Metrics"
        case .batSwing: "Bat Swing"
        case .roster: "Roster"
        case .divePlan: "Dive Plan"
        case .hsaData: "HSA Data"
        case .sleep: "Sleep"
        case .software: "Software"
        case .challengeResult: "Challenge Result"
        case .userBehaviorLog: "User Behavior Log"
        case .chronoRound: "Chrono Round"
        case .chronoShot: "Chrono Shot"
        case .chronoScorecard: "Chrono Scorecard"
        case .paceBands: "Pace Bands"
        case .sportsBackup: "Sports Backup"
        case .device58: "Device"
        case .muscleMap: "Muscle Map"
        case .runningTrack: "Running Track"
        case .ecg: "ECG"
        case .benchmark: "Benchmark"
        case .powerGuidance: "Power Guidance"
        case .fitType64: "Type 64"
        case .calendar: "Calendar"
        case .fitType66: "Type 66"
        case .fitType67: "Type 67"
        case .hrvStatus: "HRV Status"
        case .hsa: "HSA"
        case .comAct: "COM Act"
        case .fbtBackup: "FBT Backup"
        case .skinTemp: "Skin Temperature"
        case .fbtPtdBackup: "FBT PTD Backup"
        case .fitType75: "Type 75"
        case .fitType76: "Type 76"
        case .schedule: "Schedule"
        case .fitType78: "Type 78"
        case .slpDisr: "SLP Disr"
        case .fitType80: "Type 80"
        case .fitType81: "Type 81"
        case .areaCourses: "Area Courses"
        case .fitType83: "Type 83"
        case .fitType85: "Type 85"
        case .fitType86: "Type 86"
        case .gear: "Gear"
        case .fitType88: "Type 88"
        case .fitType89: "Type 89"
        case .fitType90: "Type 90"
        case .fitType91: "Type 91"
        case .fitType92: "Type 92"
        case .fitType93: "Type 93"
        case .fitType94: "Type 94"
        case .fitType95: "Type 95"
        case .fitType96: "Type 96"
        case .fitType97: "Type 97"
        case .fitType98: "Type 98"
        case .fitType99: "Type 99"
        case .downloadCourse: "Download Course"
        case .unknown255_008: "Unknown"
        case .prg: "PRG"
        case .unknown255_020: "Unknown"
        case .unknown255_022: "Unknown"
        case .errorShutdownReports: "Error Shutdown Reports"
        case .iqErrorReports: "IQ Error Reports"
        case .golfScorecard: "Golf Scorecard"
        case .ulfLogs: "ULF Logs"
        case .kpi: "KPI"
        }
    }

    public var typeName: String? {
        switch self {
        case .deviceXml: "DEVICE_XML"
        case .errorShutdownReports: "ErrorShutdownReports"
        case .iqErrorReports: "IQErrorReports"
        case .golfScorecard: "GOLF_SCORECARD"
        case .ulfLogs: "ULFLogs"
        case .kpi: "KPI"
        default: isFitFile ? "FIT_TYPE_\(subType)" : nil
        }
    }

    public static func findByTypeName(_ name: String) -> GarminFileType? {
        allCases.first { $0.typeName?.caseInsensitiveCompare(name) == .orderedSame }
    }

    public static func from(dataType: UInt8, subType: UInt8) -> GarminFileType? {
        allCases.first { $0.dataType == dataType && $0.subType == subType }
    }
}

extension GarminFileType {
    private static let allCases: [GarminFileType] = [
        .directory, .unknown_1_0, .deviceXml, .device1, .settings, .sports,
        .activity, .workouts, .courses, .schedules, .location, .weight,
        .totals, .goals, .map, .debug, .bloodPressure, .monitorA, .fitType16,
        .fitType17, .fitType18, .fitType19, .summary, .glucose,
        .trackingRecords, .trackingEvents, .fitType24, .vector, .fitType26,
        .fitType27, .monitorDaily, .records, .alert, .unknown31, .monitor,
        .mltSport, .segments, .segmentList, .golf, .clubs, .score,
        .adjustments, .hmd, .changelog, .fitType42, .fitType43, .metrics,
        .batSwing, .roster, .divePlan, .hsaData, .sleep, .software,
        .challengeResult, .userBehaviorLog, .chronoRound, .chronoShot,
        .chronoScorecard, .paceBands, .sportsBackup, .device58, .muscleMap,
        .runningTrack, .ecg, .benchmark, .powerGuidance, .fitType64,
        .calendar, .fitType66, .fitType67, .hrvStatus, .hsa, .comAct,
        .fbtBackup, .skinTemp, .fbtPtdBackup, .fitType75, .fitType76,
        .schedule, .fitType78, .slpDisr, .fitType80, .fitType81,
        .areaCourses, .fitType83, .fitType85, .fitType86, .gear, .fitType88,
        .fitType89, .fitType90, .fitType91, .fitType92, .fitType93,
        .fitType94, .fitType95, .fitType96, .fitType97, .fitType98,
        .fitType99, .downloadCourse, .unknown255_008, .prg, .unknown255_020,
        .unknown255_022, .errorShutdownReports, .iqErrorReports,
        .golfScorecard, .ulfLogs, .kpi,
    ]
}
