import Domain
import GarminCore

/// Bidirectional mapper between the GarminCore ``GarminFileType`` and the
/// Domain ``GarminSyncFileType``.
///
/// The forward direction covers detection results (file-list item type
/// names, FIT file-type detection): an unresolvable type maps to
/// `.unknown`. The reverse direction covers commands into Data (FIT
/// parsing, manual type selection): `.unknown` has no protocol
/// counterpart and maps to `nil`.
public enum GarminSyncFileTypeMapper {
    /// Maps a GarminCore file type to the Domain enum; `nil` (an
    /// unresolvable type) maps to `.unknown`.
    public static func toDomain(_ fileType: GarminFileType?) -> GarminSyncFileType {
        guard let fileType else { return .unknown }
        switch fileType {
        case .directory: return .directory
        case .unknown_1_0: return .unknown_1_0
        case .deviceXml: return .deviceXml
        case .device1: return .device1
        case .settings: return .settings
        case .sports: return .sports
        case .activity: return .activity
        case .workouts: return .workouts
        case .courses: return .courses
        case .schedules: return .schedules
        case .location: return .location
        case .weight: return .weight
        case .totals: return .totals
        case .goals: return .goals
        case .map: return .map
        case .debug: return .debug
        case .bloodPressure: return .bloodPressure
        case .monitorA: return .monitorA
        case .fitType16: return .fitType16
        case .fitType17: return .fitType17
        case .fitType18: return .fitType18
        case .fitType19: return .fitType19
        case .summary: return .summary
        case .glucose: return .glucose
        case .trackingRecords: return .trackingRecords
        case .trackingEvents: return .trackingEvents
        case .fitType24: return .fitType24
        case .vector: return .vector
        case .fitType26: return .fitType26
        case .fitType27: return .fitType27
        case .monitorDaily: return .monitorDaily
        case .records: return .records
        case .alert: return .alert
        case .unknown31: return .unknown31
        case .monitor: return .monitor
        case .mltSport: return .mltSport
        case .segments: return .segments
        case .segmentList: return .segmentList
        case .golf: return .golf
        case .clubs: return .clubs
        case .score: return .score
        case .adjustments: return .adjustments
        case .hmd: return .hmd
        case .changelog: return .changelog
        case .fitType42: return .fitType42
        case .fitType43: return .fitType43
        case .metrics: return .metrics
        case .batSwing: return .batSwing
        case .roster: return .roster
        case .divePlan: return .divePlan
        case .hsaData: return .hsaData
        case .sleep: return .sleep
        case .software: return .software
        case .challengeResult: return .challengeResult
        case .userBehaviorLog: return .userBehaviorLog
        case .chronoRound: return .chronoRound
        case .chronoShot: return .chronoShot
        case .chronoScorecard: return .chronoScorecard
        case .paceBands: return .paceBands
        case .sportsBackup: return .sportsBackup
        case .device58: return .device58
        case .muscleMap: return .muscleMap
        case .runningTrack: return .runningTrack
        case .ecg: return .ecg
        case .benchmark: return .benchmark
        case .powerGuidance: return .powerGuidance
        case .fitType64: return .fitType64
        case .calendar: return .calendar
        case .fitType66: return .fitType66
        case .fitType67: return .fitType67
        case .hrvStatus: return .hrvStatus
        case .hsa: return .hsa
        case .comAct: return .comAct
        case .fbtBackup: return .fbtBackup
        case .skinTemp: return .skinTemp
        case .fbtPtdBackup: return .fbtPtdBackup
        case .fitType75: return .fitType75
        case .fitType76: return .fitType76
        case .schedule: return .schedule
        case .fitType78: return .fitType78
        case .slpDisr: return .slpDisr
        case .fitType80: return .fitType80
        case .fitType81: return .fitType81
        case .areaCourses: return .areaCourses
        case .fitType83: return .fitType83
        case .fitType85: return .fitType85
        case .fitType86: return .fitType86
        case .gear: return .gear
        case .fitType88: return .fitType88
        case .fitType89: return .fitType89
        case .fitType90: return .fitType90
        case .fitType91: return .fitType91
        case .fitType92: return .fitType92
        case .fitType93: return .fitType93
        case .fitType94: return .fitType94
        case .fitType95: return .fitType95
        case .fitType96: return .fitType96
        case .fitType97: return .fitType97
        case .fitType98: return .fitType98
        case .fitType99: return .fitType99
        case .downloadCourse: return .downloadCourse
        case .unknown255_008: return .unknown255_008
        case .prg: return .prg
        case .unknown255_020: return .unknown255_020
        case .unknown255_022: return .unknown255_022
        case .errorShutdownReports: return .errorShutdownReports
        case .iqErrorReports: return .iqErrorReports
        case .golfScorecard: return .golfScorecard
        case .ulfLogs: return .ulfLogs
        case .kpi: return .kpi
        }
    }

    /// Maps a Domain file type back to GarminCore; `.unknown` maps to
    /// `nil`.
    public static func toCore(_ fileType: GarminSyncFileType) -> GarminFileType? {
        switch fileType {
        case .unknown: return nil
        case .directory: return .directory
        case .unknown_1_0: return .unknown_1_0
        case .deviceXml: return .deviceXml
        case .device1: return .device1
        case .settings: return .settings
        case .sports: return .sports
        case .activity: return .activity
        case .workouts: return .workouts
        case .courses: return .courses
        case .schedules: return .schedules
        case .location: return .location
        case .weight: return .weight
        case .totals: return .totals
        case .goals: return .goals
        case .map: return .map
        case .debug: return .debug
        case .bloodPressure: return .bloodPressure
        case .monitorA: return .monitorA
        case .fitType16: return .fitType16
        case .fitType17: return .fitType17
        case .fitType18: return .fitType18
        case .fitType19: return .fitType19
        case .summary: return .summary
        case .glucose: return .glucose
        case .trackingRecords: return .trackingRecords
        case .trackingEvents: return .trackingEvents
        case .fitType24: return .fitType24
        case .vector: return .vector
        case .fitType26: return .fitType26
        case .fitType27: return .fitType27
        case .monitorDaily: return .monitorDaily
        case .records: return .records
        case .alert: return .alert
        case .unknown31: return .unknown31
        case .monitor: return .monitor
        case .mltSport: return .mltSport
        case .segments: return .segments
        case .segmentList: return .segmentList
        case .golf: return .golf
        case .clubs: return .clubs
        case .score: return .score
        case .adjustments: return .adjustments
        case .hmd: return .hmd
        case .changelog: return .changelog
        case .fitType42: return .fitType42
        case .fitType43: return .fitType43
        case .metrics: return .metrics
        case .batSwing: return .batSwing
        case .roster: return .roster
        case .divePlan: return .divePlan
        case .hsaData: return .hsaData
        case .sleep: return .sleep
        case .software: return .software
        case .challengeResult: return .challengeResult
        case .userBehaviorLog: return .userBehaviorLog
        case .chronoRound: return .chronoRound
        case .chronoShot: return .chronoShot
        case .chronoScorecard: return .chronoScorecard
        case .paceBands: return .paceBands
        case .sportsBackup: return .sportsBackup
        case .device58: return .device58
        case .muscleMap: return .muscleMap
        case .runningTrack: return .runningTrack
        case .ecg: return .ecg
        case .benchmark: return .benchmark
        case .powerGuidance: return .powerGuidance
        case .fitType64: return .fitType64
        case .calendar: return .calendar
        case .fitType66: return .fitType66
        case .fitType67: return .fitType67
        case .hrvStatus: return .hrvStatus
        case .hsa: return .hsa
        case .comAct: return .comAct
        case .fbtBackup: return .fbtBackup
        case .skinTemp: return .skinTemp
        case .fbtPtdBackup: return .fbtPtdBackup
        case .fitType75: return .fitType75
        case .fitType76: return .fitType76
        case .schedule: return .schedule
        case .fitType78: return .fitType78
        case .slpDisr: return .slpDisr
        case .fitType80: return .fitType80
        case .fitType81: return .fitType81
        case .areaCourses: return .areaCourses
        case .fitType83: return .fitType83
        case .fitType85: return .fitType85
        case .fitType86: return .fitType86
        case .gear: return .gear
        case .fitType88: return .fitType88
        case .fitType89: return .fitType89
        case .fitType90: return .fitType90
        case .fitType91: return .fitType91
        case .fitType92: return .fitType92
        case .fitType93: return .fitType93
        case .fitType94: return .fitType94
        case .fitType95: return .fitType95
        case .fitType96: return .fitType96
        case .fitType97: return .fitType97
        case .fitType98: return .fitType98
        case .fitType99: return .fitType99
        case .downloadCourse: return .downloadCourse
        case .unknown255_008: return .unknown255_008
        case .prg: return .prg
        case .unknown255_020: return .unknown255_020
        case .unknown255_022: return .unknown255_022
        case .errorShutdownReports: return .errorShutdownReports
        case .iqErrorReports: return .iqErrorReports
        case .golfScorecard: return .golfScorecard
        case .ulfLogs: return .ulfLogs
        case .kpi: return .kpi
        }
    }
}
