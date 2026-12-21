import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct LiveViewModelTests {
    @Test
    func exposesSevenMetricRows() {
        let sut = LiveViewModel(repository: StubLiveMetricsRepository())

        #expect(sut.metricRows.count == 7)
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
            activeCalories: 200,
            floorsAscended: 12,
            floorsDescended: 3,
            bodyBattery: 85
        ))

        let rows = sut.metricRows
        #expect(rows[0].title == String(localized: "Heart Rate"))
        #expect(rows[0].value == String(format: NSLocalizedString("%d bpm", comment: ""), 72))
        #expect(rows[1].title == String(localized: "Steps"))
        #expect(rows[1].value == String(format: NSLocalizedString("%d", comment: ""), 1234))
        #expect(rows[2].title == String(localized: "Total Calories"))
        #expect(rows[2].value == String(format: NSLocalizedString("%d kcal", comment: ""), 500))
        #expect(rows[3].title == String(localized: "Active Calories"))
        #expect(rows[3].value == String(format: NSLocalizedString("%d kcal", comment: ""), 200))
        #expect(rows[4].title == String(localized: "Passive Calories"))
        #expect(rows[4].value == String(format: NSLocalizedString("%d kcal", comment: ""), 300))
        #expect(rows[5].title == String(localized: "Floors"))
        #expect(rows[5].value == String(format: NSLocalizedString("%d up / %d down", comment: ""), 12, 3))
        #expect(rows[6].title == String(localized: "Body Battery"))
        #expect(rows[6].value == String(format: NSLocalizedString("%d%%", comment: ""), 85))
    }

    @Test
    func passiveCaloriesAreTotalMinusActive() {
        let repository = StubLiveMetricsRepository()
        let sut = LiveViewModel(repository: repository)

        repository.snapshotSubject.send(LiveMetricsSnapshot(calories: 500, activeCalories: 200))

        let rows = sut.metricRows
        #expect(rows[2].value == String(format: NSLocalizedString("%d kcal", comment: ""), 500))
        #expect(rows[3].value == String(format: NSLocalizedString("%d kcal", comment: ""), 200))
        #expect(rows[4].value == String(format: NSLocalizedString("%d kcal", comment: ""), 300))
    }

    @Test
    func missingActiveCaloriesKeepsActiveAndPassiveRowsOnPlaceholder() {
        let repository = StubLiveMetricsRepository()
        let sut = LiveViewModel(repository: repository)
        let waiting = String(localized: "Waiting for data…")

        repository.snapshotSubject.send(LiveMetricsSnapshot(calories: 500))

        let rows = sut.metricRows
        #expect(rows[2].value == String(format: NSLocalizedString("%d kcal", comment: ""), 500))
        #expect(rows[3].value == waiting)
        #expect(rows[4].value == waiting)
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
        #expect(rows[5].value == waiting)
        #expect(rows[6].value == waiting)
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
        #expect(rows.count == 6)
        #expect(rows.allSatisfy { $0.title != String(localized: "Floors") })
    }

    @Test
    func unsupportedCaloriesHideAllThreeCalorieRows() {
        let repository = StubLiveMetricsRepository()
        let sut = LiveViewModel(repository: repository)

        repository.unsupportedMetricsSubject.send([.calories])

        let rows = sut.metricRows
        #expect(rows.count == 4)
        #expect(rows.allSatisfy {
            $0.title != String(localized: "Total Calories")
                && $0.title != String(localized: "Active Calories")
                && $0.title != String(localized: "Passive Calories")
        })
    }

    @Test
    func supportedRowsKeepValuesWhenAMetricIsUnsupported() {
        let repository = StubLiveMetricsRepository()
        let sut = LiveViewModel(repository: repository)
        repository.snapshotSubject.send(LiveMetricsSnapshot(heartRate: 72, floorsAscended: 12, floorsDescended: 3))
        repository.unsupportedMetricsSubject.send([.floors])

        let rows = sut.metricRows
        #expect(rows.count == 6)
        #expect(rows[0].value == String(format: NSLocalizedString("%d bpm", comment: ""), 72))
    }

    @Test
    func rowsReturnWhenMetricBecomesSupported() {
        let repository = StubLiveMetricsRepository()
        let sut = LiveViewModel(repository: repository)

        repository.unsupportedMetricsSubject.send([.floors])
        #expect(sut.metricRows.count == 6)

        repository.unsupportedMetricsSubject.send([])
        #expect(sut.metricRows.count == 7)
    }
}
