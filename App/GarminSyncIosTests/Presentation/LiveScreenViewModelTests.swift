import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct LiveScreenViewModelTests {
    @Test
    func exposesSevenMetricRows() {
        let (sut, _, _, _, _) = makeViewModel()

        #expect(sut.metricRows.count == 7)
    }

    @Test
    func rowsShowWaitingPlaceholderWithoutSnapshot() {
        let (sut, _, _, _, _) = makeViewModel()
        let waiting = String(localized: "Waiting for data…")

        #expect(sut.metricRows.allSatisfy { $0.value == waiting })
    }

    @Test
    func rowsShowLatestValuesWhenSnapshotArrives() {
        let (sut, _, snapshotSubject, _, _) = makeViewModel()

        snapshotSubject.send(LiveMetricsSnapshot(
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
        let (sut, _, snapshotSubject, _, _) = makeViewModel()

        snapshotSubject.send(LiveMetricsSnapshot(calories: 500, activeCalories: 200))

        let rows = sut.metricRows
        #expect(rows[2].value == String(format: NSLocalizedString("%d kcal", comment: ""), 500))
        #expect(rows[3].value == String(format: NSLocalizedString("%d kcal", comment: ""), 200))
        #expect(rows[4].value == String(format: NSLocalizedString("%d kcal", comment: ""), 300))
    }

    @Test
    func missingActiveCaloriesKeepsActiveAndPassiveRowsOnPlaceholder() {
        let (sut, _, snapshotSubject, _, _) = makeViewModel()
        let waiting = String(localized: "Waiting for data…")

        snapshotSubject.send(LiveMetricsSnapshot(calories: 500))

        let rows = sut.metricRows
        #expect(rows[2].value == String(format: NSLocalizedString("%d kcal", comment: ""), 500))
        #expect(rows[3].value == waiting)
        #expect(rows[4].value == waiting)
    }

    @Test
    func partialSnapshotKeepsPlaceholderForMissingMetrics() {
        let (sut, _, snapshotSubject, _, _) = makeViewModel()
        let waiting = String(localized: "Waiting for data…")

        snapshotSubject.send(LiveMetricsSnapshot(heartRate: 72))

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
        let (sut, _, _, isActiveSubject, _) = makeViewModel()

        isActiveSubject.send(true)

        #expect(sut.isActive == true)
    }

    @Test
    func snapshotClearsBackToPlaceholders() {
        let (sut, _, snapshotSubject, _, _) = makeViewModel()
        let waiting = String(localized: "Waiting for data…")
        snapshotSubject.send(LiveMetricsSnapshot(heartRate: 72))

        snapshotSubject.send(nil)

        #expect(sut.metricRows.allSatisfy { $0.value == waiting })
    }

    @Test
    func startAndStopForwardToRepository() {
        let (sut, repository, _, _, _) = makeViewModel()

        sut.start()
        sut.stop()

        #expect(repository.startVoidCallsCount == 1)
        #expect(repository.stopVoidCallsCount == 1)
    }

    @Test
    func unsupportedMetricsHideTheirRows() {
        let (sut, _, _, _, unsupportedMetricsSubject) = makeViewModel()

        unsupportedMetricsSubject.send([.floors])

        let rows = sut.metricRows
        #expect(rows.count == 6)
        #expect(rows.allSatisfy { $0.title != String(localized: "Floors") })
    }

    @Test
    func unsupportedCaloriesHideAllThreeCalorieRows() {
        let (sut, _, _, _, unsupportedMetricsSubject) = makeViewModel()

        unsupportedMetricsSubject.send([.calories])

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
        let (sut, _, snapshotSubject, _, unsupportedMetricsSubject) = makeViewModel()
        snapshotSubject.send(LiveMetricsSnapshot(heartRate: 72, floorsAscended: 12, floorsDescended: 3))
        unsupportedMetricsSubject.send([.floors])

        let rows = sut.metricRows
        #expect(rows.count == 6)
        #expect(rows[0].value == String(format: NSLocalizedString("%d bpm", comment: ""), 72))
    }

    @Test
    func rowsReturnWhenMetricBecomesSupported() {
        let (sut, _, _, _, unsupportedMetricsSubject) = makeViewModel()

        unsupportedMetricsSubject.send([.floors])
        #expect(sut.metricRows.count == 6)

        unsupportedMetricsSubject.send([])
        #expect(sut.metricRows.count == 7)
    }

    private func makeViewModel() -> (
        LiveScreenViewModel,
        LiveMetricsRepositoryMock,
        CurrentValueSubject<LiveMetricsSnapshot?, Never>,
        CurrentValueSubject<Bool, Never>,
        CurrentValueSubject<Set<LiveMetric>, Never>
    ) {
        let repository = LiveMetricsRepositoryMock()
        let snapshotSubject = CurrentValueSubject<LiveMetricsSnapshot?, Never>(nil)
        let isActiveSubject = CurrentValueSubject<Bool, Never>(false)
        let unsupportedMetricsSubject = CurrentValueSubject<Set<LiveMetric>, Never>([])
        repository.underlyingSnapshot = snapshotSubject.eraseToAnyPublisher()
        repository.underlyingIsActive = isActiveSubject.eraseToAnyPublisher()
        repository.underlyingUnsupportedMetrics = unsupportedMetricsSubject.eraseToAnyPublisher()
        let sut = LiveScreenViewModel(repository: repository)
        return (sut, repository, snapshotSubject, isActiveSubject, unsupportedMetricsSubject)
    }
}
