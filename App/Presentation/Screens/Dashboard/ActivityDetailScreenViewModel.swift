import Domain
import Foundation
import SwiftUI

@MainActor
public final class ActivityDetailScreenViewModel: ObservableObject {
    @Published var selectedRange: GraphRange = .day
    @Published var series: [GraphSeriesSnapshot.Metric: GraphSeriesSnapshot] = [:]
    @Published var dailyActivity: [DailyActivityTotal] = []
    @Published var lastSyncDate: Date?
    /// The device whose persisted data this screen renders: the connected
    /// watch, or the last known device while disconnected.
    @Published var dataDeviceId: String?

    /// The four chart metrics sharing the one range switcher.
    private static let chartMetrics: [GraphSeriesSnapshot.Metric] = [
        .steps, .calories, .activeCalories, .intensiveMinutes,
    ]

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let healthStatsUseCase: DashboardHealthStatsUseCaseProtocol
    private let graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    /// Structured subscriptions to the state streams; cancelled with the
    /// view model.
    private var stateTasks: [Task<Void, Never>] = []
    private var hasLoaded = false

    public init(
        stateUseCase: DashboardStateUseCaseProtocol,
        healthStatsUseCase: DashboardHealthStatsUseCaseProtocol,
        graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.healthStatsUseCase = healthStatsUseCase
        self.graphSeriesUseCase = graphSeriesUseCase
        let state = stateUseCase.execute()
        stateTasks.append(Task { [weak self] in
            for await value in state.dataDeviceId {
                guard let self else { break }
                guard self.dataDeviceId != value else { continue }
                self.dataDeviceId = value
                if self.hasLoaded {
                    await self.load()
                }
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.lastSyncDate {
                self?.lastSyncDate = value
            }
        })
    }

    /// Loads the daily activity totals and the bucketed series of every
    /// chart metric for the selected range. The heavy aggregation runs in a
    /// `@concurrent` task so it never occupies the Main actor.
    func load() async {
        hasLoaded = true
        guard let deviceId = dataDeviceId else {
            dailyActivity = []
            series = [:]
            return
        }
        let range = selectedRange
        let healthStats = healthStatsUseCase
        let graphSeries = graphSeriesUseCase
        let chartMetrics = Self.chartMetrics
        let (snapshot, loaded) = await Task { @concurrent in
            let snapshot = await healthStats.execute(deviceId: deviceId, now: Date())
            var loaded: [GraphSeriesSnapshot.Metric: GraphSeriesSnapshot] = [:]
            for metric in chartMetrics {
                loaded[metric] = await graphSeries.execute(
                    deviceId: deviceId,
                    metric: metric,
                    range: range,
                    now: Date()
                )
            }
            return (snapshot, loaded)
        }.value
        guard !Task.isCancelled else { return }
        dailyActivity = snapshot.dailyActivity
        series = loaded
    }

    /// The most recent day that has any synced activity data, the same day
    /// the Summary Activity card shows (D10/D11).
    var latestActivityTotal: DailyActivityTotal? {
        dailyActivity.last { total in
            total.steps != nil || total.calories != nil || total.activeCalories != nil
                || total.distance != nil || total.ascent != nil
        }
    }

    /// The two rings of the latest day, outermost first: Move (the day's
    /// active calories against the daily goal) and Exercise (the day's
    /// intensive minutes against the daily goal).
    var activityRings: [ActivityRingsView.Ring] {
        [
            ActivityRingsView.Ring(
                label: "Move",
                value: latestActivityTotal?.activeCalories,
                goal: ActivityRingsView.moveGoalCalories,
                unit: "KCAL",
                color: ActivityRingsView.moveRingColor
            ),
            ActivityRingsView.Ring(
                label: "Exercise",
                value: latestActivityTotal.flatMap { intensiveMinutes(for: $0) }.map { Double($0) },
                goal: ActivityRingsView.exerciseGoalMinutes,
                unit: "MIN",
                color: ActivityRingsView.exerciseRingColor
            ),
        ]
    }

    /// Intensive minutes of a day: moderate + vigorous, or nil when the day
    /// carries neither value.
    func intensiveMinutes(for total: DailyActivityTotal) -> Int? {
        if total.moderateMinutes == nil && total.vigorousMinutes == nil { return nil }
        return (total.moderateMinutes ?? 0) + (total.vigorousMinutes ?? 0)
    }

    /// Bar points of one chart metric for the loaded range.
    func barPoints(for metric: GraphSeriesSnapshot.Metric) -> [InspectableBarChart.BarPoint] {
        (series[metric]?.points ?? []).map {
            InspectableBarChart.BarPoint(day: $0.date, value: $0.value)
        }
    }
}
