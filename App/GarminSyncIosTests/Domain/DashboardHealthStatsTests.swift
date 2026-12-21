import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct DashboardHealthStatsTests {
    @Test
    func filtersHeartRateHistoryToLast24Hours() async throws {
        let now = Date()
        let inside = HeartRatePoint(timestamp: now.addingTimeInterval(-2 * 60 * 60), heartRate: 120)
        let outside = HeartRatePoint(timestamp: now.addingTimeInterval(-30 * 60 * 60), heartRate: 110)
        let repository = HealthStatsRepositoryMock()
        repository.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReturnValue = [outside, inside]
        repository.dailyActivityTotalsDeviceIdStringSinceDateDailyActivityTotalReturnValue = []
        let useCase = DashboardHealthStats(repository: repository)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.heartRateHistory == [inside])
        let invocations = repository.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReceivedInvocations
        let request = try #require(invocations.first)
        #expect(request.deviceId == "device-1")
        #expect(request.since == now.addingTimeInterval(-24 * 60 * 60))
    }

    @Test
    func filtersDailyActivityToLast7CalendarDays() async throws {
        let calendar = Calendar.current
        let now = Date()
        let today = calendar.startOfDay(for: now)
        let weekStart = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        let tooOld = calendar.date(byAdding: .day, value: -8, to: today) ?? today
        let repository = HealthStatsRepositoryMock()
        repository.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReturnValue = []
        repository.dailyActivityTotalsDeviceIdStringSinceDateDailyActivityTotalReturnValue = [
            DailyActivityTotal(date: tooOld, steps: 100, calories: 40, activeCalories: 25),
            DailyActivityTotal(
                date: today, steps: 500, calories: 120, activeCalories: 80,
                moderateMinutes: 20, vigorousMinutes: 5, distance: 5_000, ascent: 120
            ),
            DailyActivityTotal(
                date: weekStart, steps: 300, calories: 80, activeCalories: 60,
                moderateMinutes: 15, distance: 3_000
            ),
        ]
        let useCase = DashboardHealthStats(repository: repository)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.dailyActivity.count == 2)
        #expect(snapshot.dailyActivity.allSatisfy { $0.date >= weekStart })
        let invocations = repository.dailyActivityTotalsDeviceIdStringSinceDateDailyActivityTotalReceivedInvocations
        let request = try #require(invocations.first)
        #expect(request.deviceId == "device-1")
        #expect(request.since == weekStart)
    }

    @Test
    func returnsLatestHeartRateFromRepository() async {
        let now = Date()
        let point = HeartRatePoint(timestamp: now.addingTimeInterval(-60), heartRate: 132)
        let repository = HealthStatsRepositoryMock()
        repository.latestHeartRateDeviceIdStringHeartRatePointReturnValue = point
        repository.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReturnValue = []
        repository.dailyActivityTotalsDeviceIdStringSinceDateDailyActivityTotalReturnValue = []
        let useCase = DashboardHealthStats(repository: repository)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.lastHeartRate == point)
        #expect(repository.latestHeartRateDeviceIdStringHeartRatePointReceivedInvocations == ["device-1"])
    }

    @Test
    func historyIsSortedAscendingByTimestamp() async {
        let now = Date()
        let later = HeartRatePoint(timestamp: now.addingTimeInterval(-60), heartRate: 130)
        let earlier = HeartRatePoint(timestamp: now.addingTimeInterval(-120), heartRate: 120)
        let repository = HealthStatsRepositoryMock()
        repository.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReturnValue = [later, earlier]
        repository.dailyActivityTotalsDeviceIdStringSinceDateDailyActivityTotalReturnValue = []
        let useCase = DashboardHealthStats(repository: repository)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.heartRateHistory == [earlier, later])
    }

    @Test
    func emptyRepositoryResultsProduceEmptySnapshot() async {
        let repository = HealthStatsRepositoryMock()
        repository.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReturnValue = []
        repository.dailyActivityTotalsDeviceIdStringSinceDateDailyActivityTotalReturnValue = []
        let useCase = DashboardHealthStats(repository: repository)

        let snapshot = await useCase.execute(deviceId: "device-1", now: Date())

        #expect(snapshot.lastHeartRate == nil)
        #expect(snapshot.heartRateHistory.isEmpty)
        #expect(snapshot.dailyActivity.isEmpty)
    }
}
