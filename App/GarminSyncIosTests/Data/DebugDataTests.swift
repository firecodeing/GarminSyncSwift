#if canImport(SwiftData)
#if DEBUG
import Foundation
import Persistence
import SwiftData
import Testing
@testable import GarminSyncIos

@MainActor
@Suite(.serialized)
struct DebugDataTests {
    private let deviceId = "debug-device-1"
    private let deviceName = "Debug Watch"
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeService() -> SyncPersistenceService {
        SyncPersistenceService(configuration: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    private func seed(_ service: SyncPersistenceService) {
        service.insertExampleData(deviceId: deviceId, deviceName: deviceName, now: fixedNow)
    }

    private func rowCount<M: PersistentModel>(_ type: M.Type, in service: SyncPersistenceService) throws -> Int {
        try service.modelContext.fetch(FetchDescriptor<M>()).count
    }

    @Test
    func seedingCreatesRowsInEverySeededModel() throws {
        let service = makeService()
        seed(service)

        #expect(try rowCount(Device.self, in: service) == 1)
        #expect(try rowCount(ActivitySample.self, in: service) > 0)
        #expect(try rowCount(SleepSession.self, in: service) == 5)
        #expect(try rowCount(SleepStageEvent.self, in: service) > 0)
        #expect(try rowCount(SleepAssessmentEntry.self, in: service) == 5)
        #expect(try rowCount(BodyBatterySample.self, in: service) > 0)
        #expect(try rowCount(StressSample.self, in: service) > 0)
        #expect(try rowCount(HrvSample.self, in: service) > 0)
        #expect(try rowCount(HrvSummaryEntry.self, in: service) > 0)
    }

    @Test
    func seededActivityCoversSevenDaysWithCumulativeCounters() async throws {
        let service = makeService()
        seed(service)

        let since = fixedNow.addingTimeInterval(-8 * 24 * 3_600)
        let totals = await service.dailyActivityTotals(deviceId: deviceId, since: since)
        #expect(totals.count == 7)
        for total in totals {
            #expect(total.steps != nil)
            #expect(total.calories != nil)
            #expect((total.steps ?? 0) >= 5_500)
        }
    }

    @Test
    func seededSleepEventsStayWithinSessionBounds() throws {
        let service = makeService()
        seed(service)

        let sessions = try service.modelContext.fetch(FetchDescriptor<SleepSession>())
        #expect(sessions.count == 5)
        let events = try service.modelContext.fetch(FetchDescriptor<SleepStageEvent>())
        #expect(!events.isEmpty)
        let validStages = ["awake", "light", "deep", "rem"]
        for event in events {
            #expect(validStages.contains(event.stage))
            let contained = sessions.contains { session in
                guard let end = session.endDate else { return false }
                return event.startDate >= session.startDate && event.endDate <= end
            }
            #expect(contained)
        }
        for session in sessions {
            guard let end = session.endDate else { continue }
            let nightEvents = events
                .filter { $0.startDate >= session.startDate && $0.startDate <= end }
                .sorted { $0.startDate < $1.startDate }
            #expect(!nightEvents.isEmpty)
            var deep = 0.0
            var light = 0.0
            var rem = 0.0
            var awake = 0.0
            for event in nightEvents {
                let duration = event.endDate.timeIntervalSince(event.startDate)
                switch event.stage {
                case "deep": deep += duration
                case "light": light += duration
                case "rem": rem += duration
                default: awake += duration
                }
            }
            #expect(abs(session.deepDuration - deep) < 0.001)
            #expect(abs(session.lightDuration - light) < 0.001)
            #expect(abs(session.remDuration - rem) < 0.001)
            #expect(abs(session.awakeDuration - awake) < 0.001)
        }
    }

    @Test
    func seededBodyBatteryRisesOvernight() throws {
        let service = makeService()
        seed(service)

        let calendar = Calendar.current
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: fixedNow))
        let dayStart = calendar.startOfDay(for: yesterday)
        let morningEnd = dayStart.addingTimeInterval(7 * 3_600)
        let samples = try service.modelContext.fetch(FetchDescriptor<BodyBatterySample>())
        let nightSamples = samples
            .filter { $0.timestamp >= dayStart && $0.timestamp < morningEnd }
            .sorted { $0.timestamp < $1.timestamp }
        #expect(!nightSamples.isEmpty)
        let firstLevel = try #require(nightSamples.first?.level)
        let peakLevel = try #require(nightSamples.compactMap(\.level).max())
        #expect(peakLevel > firstLevel)
    }

    @Test
    func insertExampleDataForRegisteredDeviceReturnsFalseWithoutRegistration() throws {
        let service = makeService()
        DeviceRegistrationStore().lastConnectedDeviceId = nil

        #expect(service.insertExampleDataForRegisteredDevice(now: fixedNow) == false)
        #expect(try service.modelContext.fetch(FetchDescriptor<Device>()).isEmpty)
    }

    @Test
    func insertExampleDataForRegisteredDeviceSeedsRegisteredDevice() throws {
        let service = makeService()
        let registeredId = UUID()
        DeviceRegistrationStore().lastConnectedDeviceId = registeredId
        defer { DeviceRegistrationStore().lastConnectedDeviceId = nil }

        #expect(service.insertExampleDataForRegisteredDevice(now: fixedNow) == true)
        let devices = try service.modelContext.fetch(FetchDescriptor<Device>())
        #expect(devices.count == 1)
        #expect(devices.first?.deviceId == registeredId.uuidString)
    }

    @Test
    func clearAllDataRemovesEveryRow() throws {
        let service = makeService()
        seed(service)

        try service.clearAllData()

        #expect(try rowCount(Device.self, in: service) == 0)
        #expect(try rowCount(ActivitySample.self, in: service) == 0)
        #expect(try rowCount(Workout.self, in: service) == 0)
        #expect(try rowCount(WorkoutLap.self, in: service) == 0)
        #expect(try rowCount(ActivityRecord.self, in: service) == 0)
        #expect(try rowCount(SleepSession.self, in: service) == 0)
        #expect(try rowCount(SleepStageEvent.self, in: service) == 0)
        #expect(try rowCount(PaiScore.self, in: service) == 0)
        #expect(try rowCount(StressSample.self, in: service) == 0)
        #expect(try rowCount(BodyBatterySample.self, in: service) == 0)
        #expect(try rowCount(Spo2Sample.self, in: service) == 0)
        #expect(try rowCount(RespirationRateSample.self, in: service) == 0)
        #expect(try rowCount(HrvSample.self, in: service) == 0)
        #expect(try rowCount(RestingHeartRateEntry.self, in: service) == 0)
        #expect(try rowCount(RestingMetabolicRateEntry.self, in: service) == 0)
        #expect(try rowCount(SleepAssessmentEntry.self, in: service) == 0)
        #expect(try rowCount(NapEntry.self, in: service) == 0)
        #expect(try rowCount(SleepDisruptionEntry.self, in: service) == 0)
        #expect(try rowCount(HrvSummaryEntry.self, in: service) == 0)
        #expect(try rowCount(WeightEntry.self, in: service) == 0)
        #expect(try rowCount(BloodPressureEntry.self, in: service) == 0)
    }
}
#endif
#endif
