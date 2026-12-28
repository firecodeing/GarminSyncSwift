import Foundation
import Testing
@testable import Domain

/// Domain: HrvNightSummary use case — the shared source of the
/// watch-reported HRV night average for both the dashboard summary and
/// the HRV detail screen.
struct HrvNightSummaryTests {
    @Test
    func latestDelegatesToTheRepository() async {
        let repository = MyDayStatsRepositoryMock()
        let summary = MyDayStatsSnapshot.HrvSummary(lastNightAverage: 48)
        repository.latestHrvSummaryDeviceIdStringMyDayStatsSnapshotHrvSummaryReturnValue = summary
        let sut = HrvNightSummary(repository: repository)

        let result = await sut.latest(deviceId: "device-1")

        #expect(result == summary)
        #expect(
            repository.latestHrvSummaryDeviceIdStringMyDayStatsSnapshotHrvSummaryCallsCount == 1
        )
    }

    @Test
    func forDayDelegatesToTheRepository() async {
        let repository = MyDayStatsRepositoryMock()
        let day = Calendar.current.startOfDay(for: Date())
        let summary = MyDayStatsSnapshot.HrvSummary(lastNightAverage: 51)
        repository.hrvSummaryDeviceIdStringForDayDayDateMyDayStatsSnapshotHrvSummaryReturnValue = summary
        let sut = HrvNightSummary(repository: repository)

        let result = await sut.forDay(deviceId: "device-1", day: day)

        #expect(result == summary)
        let invocations = repository
            .hrvSummaryDeviceIdStringForDayDayDateMyDayStatsSnapshotHrvSummaryReceivedInvocations
        #expect(invocations.count == 1)
        #expect(invocations.first?.deviceId == "device-1")
        #expect(invocations.first?.day == day)
    }

    @Test
    func nilSummariesPropagate() async {
        let repository = MyDayStatsRepositoryMock()
        let sut = HrvNightSummary(repository: repository)

        #expect(await sut.latest(deviceId: "device-1") == nil)
        #expect(await sut.forDay(deviceId: "device-1", day: Date()) == nil)
    }
}
