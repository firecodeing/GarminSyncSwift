import Foundation
import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct ActivityDetailScreenViewModelTests {
    private struct Fixture {
        let sut: ActivityDetailScreenViewModel
        let activityDetailUseCase: ActivityDetailUseCaseProtocolMock
        let graphSeriesUseCase: GraphSeriesUseCaseProtocolMock
        let dataDeviceId: TestStreamSource<String?>
    }

    @Test
    func loadPopulatesDataForDataDeviceWithoutConnection() async {
        let fixture = await makeViewModel()
        let deviceId = UUID().uuidString
        let total = DailyActivityTotal(date: Date(), steps: 100, calories: 50)
        fixture.activityDetailUseCase
            .dailyActivityTotalsDeviceIdStringSinceDateDailyActivityTotalReturnValue = [total]
        fixture.graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            GraphSeriesSnapshot(metric: .steps, range: .day)

        // No device is ever connected: the fallback data device id drives
        // the load while disconnected.
        fixture.dataDeviceId.yield(deviceId)
        #expect(await waitUntil { fixture.sut.dataDeviceId == deviceId })
        await fixture.sut.load()

        #expect(fixture.sut.dailyActivity == [total])
        #expect(fixture.sut.series.count == 4)
        let requests = fixture.graphSeriesUseCase
            // swiftlint:disable:next line_length generated mock identifier
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        #expect(requests.count == 4)
        #expect(requests.map { $0.deviceId } == Array(repeating: deviceId, count: 4))
    }

    @Test
    func loadWithoutDataDeviceClearsData() async {
        let fixture = await makeViewModel()
        fixture.sut.dailyActivity = [DailyActivityTotal(date: Date(), steps: 100, calories: 50)]
        fixture.sut.series = [.steps: GraphSeriesSnapshot(metric: .steps, range: .day)]

        await fixture.sut.load()

        #expect(fixture.sut.dailyActivity.isEmpty)
        #expect(fixture.sut.series.isEmpty)
    }

    // MARK: - Day navigation (AC-D11)

    @Test
    func loadForAnchorsTheDaySeriesAtTheSelectedDay() async throws {
        let fixture = await makeViewModel()
        let deviceId = UUID().uuidString
        fixture.dataDeviceId.yield(deviceId)
        #expect(await waitUntil { fixture.sut.dataDeviceId == deviceId })
        let calendar = Calendar.current
        let selected = calendar.date(byAdding: .day, value: -3, to: Date()) ?? Date()

        await fixture.sut.load(for: selected)

        #expect(fixture.sut.selectedDate == calendar.startOfDay(for: selected))
        let requests = fixture.graphSeriesUseCase
            // swiftlint:disable:next line_length generated mock identifier
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        // The Day range is anchored at the end of the selected day so its
        // rolling 24 h window is exactly that calendar day.
        let expectedAnchor = try #require(
            calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: selected))
        )
        #expect(requests.allSatisfy { $0.now == expectedAnchor })
    }

    @Test
    func loadForClampsAtTodayAndTheWindowStart() async {
        let fixture = await makeViewModel()
        fixture.dataDeviceId.yield(UUID().uuidString)
        #expect(await waitUntil { fixture.sut.dataDeviceId != nil })

        await fixture.sut.load(for: Date().addingTimeInterval(5 * 24 * 3_600))
        #expect(Calendar.current.isDate(fixture.sut.selectedDate, inSameDayAs: Date()))
        #expect(fixture.sut.canGoNext == false)

        await fixture.sut.load(for: Date().addingTimeInterval(-100 * 24 * 3_600))
        #expect(fixture.sut.selectedDate == fixture.sut.navigationWindowStart)
        #expect(fixture.sut.canGoPrevious == false)
    }

    @Test
    func navigatedDayWithoutTotalsRendersEmDashes() async {
        let fixture = await makeViewModel()
        fixture.dataDeviceId.yield(UUID().uuidString)
        #expect(await waitUntil { fixture.sut.dataDeviceId != nil })

        await fixture.sut.load(for: Date().addingTimeInterval(-2 * 24 * 3_600))

        #expect(fixture.sut.selectedTotal == nil)
        #expect(fixture.sut.stepsValue == "—")
        #expect(fixture.sut.stepsTakeaway == nil)
        #expect(fixture.sut.activeCaloriesValue == "—")
        #expect(fixture.sut.distanceValue == "—")
        #expect(fixture.sut.floorsValue == "—")
        #expect(fixture.sut.intensiveMinutesValue == "—")
    }

    // MARK: - Day derivations (AC-D6, A5)

    @Test
    func selectedTotalFollowsTheSelectedDate() async {
        let fixture = await makeViewModel()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        fixture.sut.dailyActivity = [
            DailyActivityTotal(date: yesterday, steps: 5_000, calories: 300),
            DailyActivityTotal(date: today, steps: 8_432, calories: 900),
        ]

        fixture.sut.selectedDate = today
        #expect(fixture.sut.selectedTotal?.steps == 8_432)
        #expect(fixture.sut.stepsValue == NumberFormatters.integer(8_432))

        fixture.sut.selectedDate = yesterday
        #expect(fixture.sut.selectedTotal?.steps == 5_000)
    }

    @Test
    func floorsValueConvertsAscentMetersPerAssumptionA5() async {
        let fixture = await makeViewModel()
        let start = Date()
        fixture.sut.dailyActivity = [
            DailyActivityTotal(date: start, steps: 100, calories: 50, ascent: 304.8),
        ]
        fixture.sut.selectedDate = start

        // 304.8 m ÷ 3.048 = 100 floors.
        #expect(fixture.sut.floorsValue == "100")

        fixture.sut.dailyActivity = [
            DailyActivityTotal(date: start, steps: 100, calories: 50, ascent: nil),
        ]
        #expect(fixture.sut.floorsValue == "—")
    }

    @Test
    func statRowDerivationsFollowTheSelectedTotal() async {
        let fixture = await makeViewModel()
        let start = Date()
        fixture.sut.dailyActivity = [
            DailyActivityTotal(
                date: start,
                steps: 8_432,
                calories: 900,
                activeCalories: 612,
                moderateMinutes: 20,
                vigorousMinutes: 10,
                distance: 6_500,
                ascent: 152.4
            ),
        ]
        fixture.sut.selectedDate = start

        #expect(fixture.sut.activeCaloriesValue == "612")
        #expect(fixture.sut.distanceValue == NumberFormatters.distance(6_500))
        // 152.4 m ÷ 3.048 = 50 floors.
        #expect(fixture.sut.floorsValue == "50")
        #expect(fixture.sut.intensiveMinutesValue == "30")
    }

    @Test
    func stepsTakeawayFollowsTheGoal() async {
        let fixture = await makeViewModel()
        let start = Date()
        fixture.sut.dailyActivity = [
            DailyActivityTotal(date: start, steps: 8_432, calories: 900),
        ]
        fixture.sut.selectedDate = start

        #expect(
            fixture.sut.stepsTakeaway
                == String(
                    format: "%@ of your %@ step goal — %@ to go.",
                    NumberFormatters.integer(8_432),
                    NumberFormatters.integer(ActivityGoals.steps),
                    NumberFormatters.integer(ActivityGoals.steps - 8_432)
                )
        )

        fixture.sut.dailyActivity = [
            DailyActivityTotal(date: start, steps: 12_000, calories: 900),
        ]
        #expect(
            fixture.sut.stepsTakeaway
                == String(
                    format: "You reached your %@ step goal.",
                    NumberFormatters.integer(ActivityGoals.steps)
                )
        )
    }

    // MARK: - Range cards

    @Test
    func rangeTotalsFollowTheSnapshotTotalValue() async {
        let fixture = await makeViewModel()
        fixture.sut.selectedRange = .week
        fixture.sut.series = [
            .steps: GraphSeriesSnapshot(
                metric: .steps,
                range: .week,
                points: [
                    GraphSeriesSnapshot.Point(date: Date(), value: 1_000),
                    GraphSeriesSnapshot.Point(date: Date(), value: 2_500),
                ],
                totalValue: 3_500
            ),
        ]

        #expect(fixture.sut.metricPoints(for: .steps).count == 2)
        #expect(fixture.sut.rangeTotalValue(for: .steps) == NumberFormatters.decimal0(3_500))
        #expect(fixture.sut.rangeTotalValue(for: .calories) == "—")
        #expect(fixture.sut.rangeLabel == "This week")
    }

    @Test
    func rangeTotalDoesNotSumThePlottedCurvePoints() async {
        let fixture = await makeViewModel()
        // The Day range plots the cumulative curve; the card shows the
        // snapshot's totalValue (the day's total), never the sum of the
        // plotted points.
        fixture.sut.selectedRange = .day
        fixture.sut.series = [
            .steps: GraphSeriesSnapshot(
                metric: .steps,
                range: .day,
                points: [
                    GraphSeriesSnapshot.Point(date: Date(), value: 336),
                    GraphSeriesSnapshot.Point(date: Date(), value: 2_729),
                ],
                totalValue: 2_830
            ),
        ]

        #expect(fixture.sut.rangeTotalValue(for: .steps) == NumberFormatters.decimal0(2_830))
    }

    @Test
    func rangeTotalIsEmDashWithoutSnapshotTotal() async {
        let fixture = await makeViewModel()
        fixture.sut.selectedRange = .day
        fixture.sut.series = [
            .steps: GraphSeriesSnapshot(
                metric: .steps,
                range: .day,
                points: [GraphSeriesSnapshot.Point(date: Date(), value: 336)]
            ),
        ]

        #expect(fixture.sut.rangeTotalValue(for: .steps) == "—")
    }

    private func makeViewModel() async -> Fixture {
        let dataDeviceId = TestStreamSource<String?>()
        let stateUseCase = DashboardStateUseCaseProtocolMock()
        stateUseCase.executeDashboardStateSnapshotReturnValue = DashboardStateSnapshot(
            connectionState: AsyncStream { _ in },
            connectedDevice: AsyncStream { _ in },
            bluetoothState: AsyncStream { _ in },
            dataDeviceId: dataDeviceId.stream,
            error: AsyncStream { _ in },
            syncState: AsyncStream { _ in },
            discoveredFiles: AsyncStream { _ in },
            downloadProgress: AsyncStream { _ in },
            batteryLevel: AsyncStream { _ in },
            lastSyncDate: AsyncStream { _ in }
        )
        let activityDetailUseCase = ActivityDetailUseCaseProtocolMock()
        activityDetailUseCase.dailyActivityTotalsDeviceIdStringSinceDateDailyActivityTotalReturnValue = []
        let goalsUseCase = UserGoalsUseCaseProtocolMock()
        goalsUseCase.stepGoalDeviceIdStringIntReturnValue = nil
        let graphSeriesUseCase = GraphSeriesUseCaseProtocolMock()
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            GraphSeriesSnapshot(metric: .steps, range: .day)
        let sut = ActivityDetailScreenViewModel(
            stateUseCase: stateUseCase,
            graphSeriesUseCase: graphSeriesUseCase,
            activityDetailUseCase: activityDetailUseCase,
            goalsUseCase: goalsUseCase
        )
        #expect(await dataDeviceId.waitForSubscription())
        return Fixture(
            sut: sut,
            activityDetailUseCase: activityDetailUseCase,
            graphSeriesUseCase: graphSeriesUseCase,
            dataDeviceId: dataDeviceId
        )
    }
}
