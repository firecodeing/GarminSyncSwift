import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct LiveViewModelTests {
    @Test
    func exposesFiveMetricRows() {
        let sut = LiveViewModel(repository: StubLiveMetricsRepository())

        #expect(sut.metricRows.count == 5)
    }

    @Test
    func rowsShowWaitingPlaceholderWithoutSnapshot() {
        let sut = LiveViewModel(repository: StubLiveMetricsRepository())
        let waiting = String(localized: "Waiting for data…")

        #expect(sut.metricRows.allSatisfy { $0.value == waiting })
    }

    @Test
    func rowsShowLatestValuesWhenSnapshotArrives() {
        let repository = StubLiveMetricsRepository()
        let sut = LiveViewModel(repository: repository)

        repository.snapshotSubject.send(LiveMetricsSnapshot(
            heartRate: 72,
            steps: 1234,
            calories: 500,
            activeCalories: 250,
            floorsAscended: 12,
            floorsDescended: 3,
            bodyBattery: 85
        ))

        let rows = sut.metricRows
        #expect(rows[0].value == String(format: NSLocalizedString("%d bpm", comment: ""), 72))
        #expect(rows[1].value == String(format: NSLocalizedString("%d", comment: ""), 1234))
        #expect(rows[2].value == String(format: NSLocalizedString("%d kcal", comment: ""), 500))
        #expect(rows[3].value == String(format: NSLocalizedString("%d up / %d down", comment: ""), 12, 3))
        #expect(rows[4].value == String(format: NSLocalizedString("%d%%", comment: ""), 85))
    }

    @Test
    func partialSnapshotKeepsPlaceholderForMissingMetrics() {
        let repository = StubLiveMetricsRepository()
        let sut = LiveViewModel(repository: repository)
        let waiting = String(localized: "Waiting for data…")

        repository.snapshotSubject.send(LiveMetricsSnapshot(heartRate: 72))

        let rows = sut.metricRows
        #expect(rows[0].value != waiting)
        #expect(rows[1].value == waiting)
        #expect(rows[2].value == waiting)
        #expect(rows[3].value == waiting)
        #expect(rows[4].value == waiting)
    }

    @Test
    func isActiveUpdatesFromRepository() {
        let repository = StubLiveMetricsRepository()
        let sut = LiveViewModel(repository: repository)

        repository.isActiveSubject.send(true)

        #expect(sut.isActive == true)
    }

    @Test
    func snapshotClearsBackToPlaceholders() {
        let repository = StubLiveMetricsRepository()
        let sut = LiveViewModel(repository: repository)
        let waiting = String(localized: "Waiting for data…")
        repository.snapshotSubject.send(LiveMetricsSnapshot(heartRate: 72))

        repository.snapshotSubject.send(nil)

        #expect(sut.metricRows.allSatisfy { $0.value == waiting })
    }

    @Test
    func startAndStopForwardToRepository() {
        let repository = StubLiveMetricsRepository()
        let sut = LiveViewModel(repository: repository)

        sut.start()
        sut.stop()

        #expect(repository.startCallCount == 1)
        #expect(repository.stopCallCount == 1)
    }

    @Test
    func unsupportedMetricsHideTheirRows() {
        let repository = StubLiveMetricsRepository()
        let sut = LiveViewModel(repository: repository)

        repository.unsupportedMetricsSubject.send([.floors])

        let rows = sut.metricRows
        #expect(rows.count == 4)
        #expect(rows.allSatisfy { $0.title != String(localized: "Floors") })
    }

    @Test
    func supportedRowsKeepValuesWhenAMetricIsUnsupported() {
        let repository = StubLiveMetricsRepository()
        let sut = LiveViewModel(repository: repository)
        repository.snapshotSubject.send(LiveMetricsSnapshot(heartRate: 72, floorsAscended: 12, floorsDescended: 3))
        repository.unsupportedMetricsSubject.send([.floors])

        let rows = sut.metricRows
        #expect(rows.count == 4)
        #expect(rows[0].value == String(format: NSLocalizedString("%d bpm", comment: ""), 72))
    }

    @Test
    func rowsReturnWhenMetricBecomesSupported() {
        let repository = StubLiveMetricsRepository()
        let sut = LiveViewModel(repository: repository)

        repository.unsupportedMetricsSubject.send([.floors])
        #expect(sut.metricRows.count == 4)

        repository.unsupportedMetricsSubject.send([])
        #expect(sut.metricRows.count == 5)
    }
}
