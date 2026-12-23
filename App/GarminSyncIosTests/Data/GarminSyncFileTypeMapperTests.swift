import Testing
@testable import Data
@testable import Domain
@testable import GarminCore

struct GarminSyncFileTypeMapperTests {
    /// Every GarminCore file-type case maps to the identically-named
    /// Domain case: the two enums mirror each other 1:1.
    @Test
    func everyCoreCaseMapsToDomainCase() {
        let cases: [(GarminFileType, GarminSyncFileType)] = [
            (.directory, .directory),
            (.unknown_1_0, .unknown_1_0),
            (.deviceXml, .deviceXml),
            (.device1, .device1),
            (.settings, .settings),
            (.sports, .sports),
            (.activity, .activity),
            (.workouts, .workouts),
            (.courses, .courses),
            (.schedules, .schedules),
            (.location, .location),
            (.weight, .weight),
            (.totals, .totals),
            (.goals, .goals),
            (.map, .map),
            (.debug, .debug),
            (.bloodPressure, .bloodPressure),
            (.monitorA, .monitorA),
            (.fitType16, .fitType16),
            (.fitType17, .fitType17),
            (.fitType18, .fitType18),
            (.fitType19, .fitType19),
            (.summary, .summary),
            (.glucose, .glucose),
            (.trackingRecords, .trackingRecords),
            (.trackingEvents, .trackingEvents),
            (.fitType24, .fitType24),
            (.vector, .vector),
            (.fitType26, .fitType26),
            (.fitType27, .fitType27),
            (.monitorDaily, .monitorDaily),
            (.records, .records),
            (.alert, .alert),
            (.unknown31, .unknown31),
            (.monitor, .monitor),
            (.mltSport, .mltSport),
            (.segments, .segments),
            (.segmentList, .segmentList),
            (.golf, .golf),
            (.clubs, .clubs),
            (.score, .score),
            (.adjustments, .adjustments),
            (.hmd, .hmd),
            (.changelog, .changelog),
            (.fitType42, .fitType42),
            (.fitType43, .fitType43),
            (.metrics, .metrics),
            (.batSwing, .batSwing),
            (.roster, .roster),
            (.divePlan, .divePlan),
            (.hsaData, .hsaData),
            (.sleep, .sleep),
            (.software, .software),
            (.challengeResult, .challengeResult),
            (.userBehaviorLog, .userBehaviorLog),
            (.chronoRound, .chronoRound),
            (.chronoShot, .chronoShot),
            (.chronoScorecard, .chronoScorecard),
            (.paceBands, .paceBands),
            (.sportsBackup, .sportsBackup),
            (.device58, .device58),
            (.muscleMap, .muscleMap),
            (.runningTrack, .runningTrack),
            (.ecg, .ecg),
            (.benchmark, .benchmark),
            (.powerGuidance, .powerGuidance),
            (.fitType64, .fitType64),
            (.calendar, .calendar),
            (.fitType66, .fitType66),
            (.fitType67, .fitType67),
            (.hrvStatus, .hrvStatus),
            (.hsa, .hsa),
            (.comAct, .comAct),
            (.fbtBackup, .fbtBackup),
            (.skinTemp, .skinTemp),
            (.fbtPtdBackup, .fbtPtdBackup),
            (.fitType75, .fitType75),
            (.fitType76, .fitType76),
            (.schedule, .schedule),
            (.fitType78, .fitType78),
            (.slpDisr, .slpDisr),
            (.fitType80, .fitType80),
            (.fitType81, .fitType81),
            (.areaCourses, .areaCourses),
            (.fitType83, .fitType83),
            (.fitType85, .fitType85),
            (.fitType86, .fitType86),
            (.gear, .gear),
            (.fitType88, .fitType88),
            (.fitType89, .fitType89),
            (.fitType90, .fitType90),
            (.fitType91, .fitType91),
            (.fitType92, .fitType92),
            (.fitType93, .fitType93),
            (.fitType94, .fitType94),
            (.fitType95, .fitType95),
            (.fitType96, .fitType96),
            (.fitType97, .fitType97),
            (.fitType98, .fitType98),
            (.fitType99, .fitType99),
            (.downloadCourse, .downloadCourse),
            (.unknown255_008, .unknown255_008),
            (.prg, .prg),
            (.unknown255_020, .unknown255_020),
            (.unknown255_022, .unknown255_022),
            (.errorShutdownReports, .errorShutdownReports),
            (.iqErrorReports, .iqErrorReports),
            (.golfScorecard, .golfScorecard),
            (.ulfLogs, .ulfLogs),
            (.kpi, .kpi),
        ]
        #expect(cases.count == 110)
        for (core, domain) in cases {
            #expect(GarminSyncFileTypeMapper.toDomain(core) == domain)
        }
    }

    @Test
    func unresolvableTypeMapsToUnknown() {
        #expect(GarminSyncFileTypeMapper.toDomain(nil) == .unknown)
    }

    @Test
    func everyDomainCaseRoundTripsThroughCore() {
        for domain in GarminSyncFileType.allCases {
            let core = GarminSyncFileTypeMapper.toCore(domain)
            #expect(GarminSyncFileTypeMapper.toDomain(core) == domain)
        }
    }

    @Test
    func unknownHasNoCoreCounterpart() {
        #expect(GarminSyncFileTypeMapper.toCore(.unknown) == nil)
    }

    @Test
    func knownDomainCasesMapToCoreCounterparts() {
        #expect(GarminSyncFileTypeMapper.toCore(.activity) == .activity)
        #expect(GarminSyncFileTypeMapper.toCore(.monitorDaily) == .monitorDaily)
        #expect(GarminSyncFileTypeMapper.toCore(.hrvStatus) == .hrvStatus)
        #expect(GarminSyncFileTypeMapper.toCore(.kpi) == .kpi)
    }
}
