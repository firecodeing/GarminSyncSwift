import Foundation
import GarminEntities
import Persistence
import SQLiteData
import Testing
@testable import Data

struct SleepStageEventPersistenceTests {
    // MARK: - Data layer: persistSleep stores each FIT stage event as a
    // SleepStageEvent while keeping the SleepSession duration aggregation
    // unchanged.

    @Test
    func persistSleepStoresEachStageEvent() async throws {
        let service = try SyncPersistenceService(database: PersistenceDatabase.makeQueue())
        try await service.persist(sleepResult(), deviceId: "device-1", deviceName: "Test Watch")

        let events = try await service.withDatabase { db in
            let deviceIds = Dictionary(
                uniqueKeysWithValues: (try Device.all.fetchAll(db)).map { ($0.id, $0.deviceId) }
            )
            return try SleepStageEvent.all.fetchAll(db).map {
                (stage: $0.stage.rawValue, deviceId: $0.deviceID.flatMap { deviceIds[$0] })
            }
        }
        #expect(events.count == 2)
        #expect(events.map(\.stage).sorted() == ["deep", "light"])
        #expect(events.allSatisfy { $0.deviceId == "device-1" })

        // The SleepSession duration aggregation is unchanged.
        let sessions = try await service.withDatabase { db in
            try SleepSession.all.fetchAll(db).map {
                (
                    deepDuration: $0.deepDuration,
                    lightDuration: $0.lightDuration,
                    remDuration: $0.remDuration,
                    awakeDuration: $0.awakeDuration
                )
            }
        }
        #expect(sessions.count == 1)
        let session = try #require(sessions.first)
        #expect(session.deepDuration == 13_800)
        #expect(session.lightDuration == 7_200)
        #expect(session.remDuration == 0)
        #expect(session.awakeDuration == 0)
    }

    @Test
    func repersistDoesNotDuplicateStageEvents() async throws {
        let service = try SyncPersistenceService(database: PersistenceDatabase.makeQueue())
        try await service.persist(sleepResult(), deviceId: "device-1", deviceName: "Test Watch")
        try await service.persist(sleepResult(), deviceId: "device-1", deviceName: "Test Watch")

        let counts = try await service.withDatabase { db -> [String: Int] in
            var result: [String: Int] = [:]
            result["SleepStageEvent"] = try SleepStageEvent.all.fetchAll(db).count
            result["SleepSession"] = try SleepSession.all.fetchAll(db).count
            return result
        }
        #expect(counts["SleepStageEvent"] == 2)
        #expect(counts["SleepSession"] == 1)
    }

    private func sleepResult() -> FitParseResult {
        let start = Date(timeIntervalSince1970: 3_000_000)
        return .sleep(FitSleepData(
            session: FitSleepSession(
                inBedStartDate: start,
                inBedEndDate: start.addingTimeInterval(28_800),
                events: [
                    FitSleepEvent(
                        startDate: start.addingTimeInterval(600),
                        endDate: start.addingTimeInterval(14_400),
                        stage: .deep
                    ),
                    FitSleepEvent(
                        startDate: start.addingTimeInterval(14_400),
                        endDate: start.addingTimeInterval(21_600),
                        stage: .light
                    ),
                ]
            ),
            assessments: [FitSleepAssessment(
                date: start,
                overallScore: 80,
                deepScore: 70,
                lightScore: 60,
                remScore: 50,
                awakeScore: 40,
                durationScore: 90,
                qualityScore: 85,
                recoveryScore: 75
            )],
            disruptions: []
        ))
    }
}
