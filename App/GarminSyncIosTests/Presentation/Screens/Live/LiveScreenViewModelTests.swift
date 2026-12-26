import Foundation
import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct LiveScreenViewModelTests {
    @Test
    func exposesSevenMetricRows() async {
        let (sut, _, _, _, _) = await makeViewModel()

        #expect(sut.metricRows.count == 7)
    }

    @Test
    func rowsShowWaitingPlaceholderWithoutSnapshot() async {
        let (sut, _, _, _, _) = await makeViewModel()
        let waiting = String(localized: "Waiting for data…")

        #expect(sut.metricRows.allSatisfy { $0.value == waiting })
    }

    @Test
    func rowsShowLatestValuesWhenSnapshotArrives() async {
        let (sut, _, snapshotSource, _, _) = await makeViewModel()

        snapshotSource.yield(LiveMetricsSnapshot(
            heartRate: 72,
            steps: 1234,
            calories: 500,
            activeCalories: 200,
            floorsAscended: 12,
            floorsDescended: 3,
            bodyBattery: 85
        ))
        #expect(await waitUntil { sut.snapshot != nil })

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
    func passiveCaloriesAreTotalMinusActive() async {
        let (sut, _, snapshotSource, _, _) = await makeViewModel()

        snapshotSource.yield(LiveMetricsSnapshot(calories: 500, activeCalories: 200))
        #expect(await waitUntil { sut.snapshot != nil })

        let rows = sut.metricRows
        #expect(rows[2].value == String(format: NSLocalizedString("%d kcal", comment: ""), 500))
        #expect(rows[3].value == String(format: NSLocalizedString("%d kcal", comment: ""), 200))
        #expect(rows[4].value == String(format: NSLocalizedString("%d kcal", comment: ""), 300))
    }

    @Test
    func missingActiveCaloriesKeepsActiveAndPassiveRowsOnPlaceholder() async {
        let (sut, _, snapshotSource, _, _) = await makeViewModel()
        let waiting = String(localized: "Waiting for data…")

        snapshotSource.yield(LiveMetricsSnapshot(calories: 500))
        #expect(await waitUntil { sut.snapshot != nil })

        let rows = sut.metricRows
        #expect(rows[2].value == String(format: NSLocalizedString("%d kcal", comment: ""), 500))
        #expect(rows[3].value == waiting)
        #expect(rows[4].value == waiting)
    }

    @Test
    func partialSnapshotKeepsPlaceholderForMissingMetrics() async {
        let (sut, _, snapshotSource, _, _) = await makeViewModel()
        let waiting = String(localized: "Waiting for data…")

        snapshotSource.yield(LiveMetricsSnapshot(heartRate: 72))
        #expect(await waitUntil { sut.snapshot != nil })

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
    func rowsUseVitalAccentTints() async {
        let (sut, _, _, _, _) = await makeViewModel()

        let rows = sut.metricRows
        #expect(rows[0].tint == VitalPalette.heart) // Heart Rate
        #expect(rows[1].tint == VitalPalette.energy) // Steps
        #expect(rows[2].tint == VitalPalette.stress) // Total Calories
        #expect(rows[3].tint == VitalPalette.stress) // Active Calories
        #expect(rows[4].tint == VitalPalette.stress) // Passive Calories
        #expect(rows[5].tint == VitalPalette.sleepDeep) // Floors
        #expect(rows[6].tint == VitalPalette.energy) // Body Battery
    }

    @Test
    func isActiveUpdatesFromUseCase() async {
        let (sut, _, _, isActiveSource, _) = await makeViewModel()

        isActiveSource.yield(true)

        #expect(await waitUntil { sut.isActive == true })
    }

    @Test
    func snapshotClearsBackToPlaceholders() async {
        let (sut, _, snapshotSource, _, _) = await makeViewModel()
        let waiting = String(localized: "Waiting for data…")
        snapshotSource.yield(LiveMetricsSnapshot(heartRate: 72))
        #expect(await waitUntil { sut.snapshot != nil })

        snapshotSource.yield(nil)

        #expect(await waitUntil { sut.snapshot == nil })
        #expect(sut.metricRows.allSatisfy { $0.value == waiting })
    }

    @Test
    func startAndStopForwardToUseCase() async {
        let (sut, useCase, _, _, _) = await makeViewModel()

        sut.start()
        sut.stop()

        #expect(await waitUntil { useCase.startVoidCallsCount == 1 })
        #expect(await waitUntil { useCase.stopVoidCallsCount == 1 })
    }

    @Test
    func unsupportedMetricsHideTheirRows() async {
        let (sut, _, _, _, unsupportedMetricsSource) = await makeViewModel()

        unsupportedMetricsSource.yield([.floors])

        #expect(await waitUntil { sut.metricRows.count == 6 })
        let rows = sut.metricRows
        #expect(rows.allSatisfy { $0.title != String(localized: "Floors") })
    }

    @Test
    func unsupportedCaloriesHideAllThreeCalorieRows() async {
        let (sut, _, _, _, unsupportedMetricsSource) = await makeViewModel()

        unsupportedMetricsSource.yield([.calories])

        #expect(await waitUntil { sut.metricRows.count == 4 })
        let rows = sut.metricRows
        #expect(rows.allSatisfy {
            $0.title != String(localized: "Total Calories")
                && $0.title != String(localized: "Active Calories")
                && $0.title != String(localized: "Passive Calories")
        })
    }

    @Test
    func supportedRowsKeepValuesWhenAMetricIsUnsupported() async {
        let (sut, _, snapshotSource, _, unsupportedMetricsSource) = await makeViewModel()
        snapshotSource.yield(LiveMetricsSnapshot(heartRate: 72, floorsAscended: 12, floorsDescended: 3))
        #expect(await waitUntil { sut.snapshot != nil })
        unsupportedMetricsSource.yield([.floors])
        #expect(await waitUntil { sut.metricRows.count == 6 })

        let rows = sut.metricRows
        #expect(rows.count == 6)
        #expect(rows[0].value == String(format: NSLocalizedString("%d bpm", comment: ""), 72))
    }

    @Test
    func rowsReturnWhenMetricBecomesSupported() async {
        let (sut, _, _, _, unsupportedMetricsSource) = await makeViewModel()

        unsupportedMetricsSource.yield([.floors])
        #expect(await waitUntil { sut.metricRows.count == 6 })

        unsupportedMetricsSource.yield([])
        #expect(await waitUntil { sut.metricRows.count == 7 })
    }

    private func makeViewModel() async -> (
        LiveScreenViewModel,
        LiveMetricsUseCaseProtocolMock,
        TestStreamSource<LiveMetricsSnapshot?>,
        TestStreamSource<Bool>,
        TestStreamSource<Set<LiveMetric>>
    ) {
        let useCase = LiveMetricsUseCaseProtocolMock()
        let snapshotSource = TestStreamSource<LiveMetricsSnapshot?>()
        let isActiveSource = TestStreamSource<Bool>()
        let unsupportedMetricsSource = TestStreamSource<Set<LiveMetric>>()
        let state = LiveMetricsStateSnapshot(
            snapshot: snapshotSource.stream,
            isActive: isActiveSource.stream,
            unsupportedMetrics: unsupportedMetricsSource.stream
        )
        useCase.executeLiveMetricsStateSnapshotReturnValue = state
        let sut = LiveScreenViewModel(useCase: useCase)
        #expect(await snapshotSource.waitForSubscription())
        #expect(await isActiveSource.waitForSubscription())
        #expect(await unsupportedMetricsSource.waitForSubscription())
        return (sut, useCase, snapshotSource, isActiveSource, unsupportedMetricsSource)
    }
}
