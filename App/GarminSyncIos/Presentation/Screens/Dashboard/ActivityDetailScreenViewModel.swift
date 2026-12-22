import Combine
import Foundation
import SwiftUI

@MainActor
final class ActivityDetailScreenViewModel: ObservableObject {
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
    private var cancellables: Set<AnyCancellable> = []
    private var hasLoaded = false

    init(
        stateUseCase: DashboardStateUseCaseProtocol,
        healthStatsUseCase: DashboardHealthStatsUseCaseProtocol,
        graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.healthStatsUseCase = healthStatsUseCase
        self.graphSeriesUseCase = graphSeriesUseCase
        let state = stateUseCase.execute()
        state.dataDeviceId.sink { [weak self] value in
            guard let self, self.dataDeviceId != value else { return }
            dataDeviceId = value
            if hasLoaded {
                Task { await load() }
            }
        }.store(in: &cancellables)
        state.lastSyncDate.sink { [weak self] value in
            self?.lastSyncDate = value
        }.store(in: &cancellables)
    }

    /// Loads the daily activity totals and the bucketed series of every
    /// chart metric for the selected range.
    func load() async {
        hasLoaded = true
        guard let deviceId = dataDeviceId else {
            dailyActivity = []
            series = [:]
            return
        }
        let snapshot = await healthStatsUseCase.execute(deviceId: deviceId, now: Date())
        var loaded: [GraphSeriesSnapshot.Metric: GraphSeriesSnapshot] = [:]
        for metric in Self.chartMetrics {
            loaded[metric] = await graphSeriesUseCase.execute(
                deviceId: deviceId,
                metric: metric,
                range: selectedRange,
                now: Date()
            )
        }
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
