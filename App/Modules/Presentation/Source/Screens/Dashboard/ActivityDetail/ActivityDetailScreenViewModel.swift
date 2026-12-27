import Domain
import Foundation
import SwiftUI

@MainActor
public final class ActivityDetailScreenViewModel: ObservableObject {
    /// The selected day, defaulting to today. Navigation clamps it to the
    /// 30-day window.
    @Published var selectedDate = Date()
    @Published var selectedRange: GraphRange = .day
    @Published var series: [GraphSeriesSnapshot.Metric: GraphSeriesSnapshot] = [:]
    /// The daily activity totals over the 30-day navigation window,
    /// ascending by date.
    @Published var dailyActivity: [DailyActivityTotal] = []
    @Published var lastSyncDate: Date?
    /// The device whose persisted data this screen renders: the connected
    /// watch, or the last known device while disconnected.
    @Published var dataDeviceId: String?
    /// The synced daily step goal from the watch's goals file, or nil when
    /// the watch has not synced one (the takeaway then falls back to the
    /// ActivityGoals design constant).
    @Published var stepGoal: Int?

    /// The four chart metrics sharing the one range switcher.
    private static let chartMetrics: [GraphSeriesSnapshot.Metric] = [
        .steps, .calories, .activeCalories, .intensiveMinutes,
    ]

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    /// Daily totals for the 30-day window: the day navigation and the
    /// hero StatRow need every day's totals (the graph series loader
    /// buckets them per metric).
    private let activityDetailUseCase: any ActivityDetailUseCaseProtocol
    /// The user's synced daily goals, for the hero takeaway.
    private let goalsUseCase: any UserGoalsUseCaseProtocol
    /// Structured subscriptions to the state streams; cancelled with the
    /// view model.
    private var stateTasks: [Task<Void, Never>] = []
    private var hasLoaded = false

    /// The day-navigation window: 30 days back.
    static let navigationWindowDays = 30

    public init(
        stateUseCase: DashboardStateUseCaseProtocol,
        graphSeriesUseCase: any GraphSeriesUseCaseProtocol,
        activityDetailUseCase: any ActivityDetailUseCaseProtocol,
        goalsUseCase: any UserGoalsUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.graphSeriesUseCase = graphSeriesUseCase
        self.activityDetailUseCase = activityDetailUseCase
        self.goalsUseCase = goalsUseCase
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

    /// Loads the daily totals of the navigation window and the bucketed
    /// series of every chart metric for the selected range. The Day range
    /// is anchored at the end of the selected day so its rolling 24 h
    /// window is exactly that calendar day; the other ranges are rolling
    /// windows ending today. The heavy aggregation runs in a `@concurrent`
    /// task so it never occupies the Main actor.
    func load() async {
        hasLoaded = true
        guard let deviceId = dataDeviceId else {
            dailyActivity = []
            series = [:]
            stepGoal = nil
            return
        }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let windowStart = calendar.date(byAdding: .day, value: -Self.navigationWindowDays, to: today) ?? today
        let day = calendar.startOfDay(for: selectedDate)
        let anchor = selectedRange == .day
            ? calendar.date(byAdding: .day, value: 1, to: day) ?? Date()
            : Date()
        let range = selectedRange
        let useCase = activityDetailUseCase
        let graphSeries = graphSeriesUseCase
        let goals = goalsUseCase
        let chartMetrics = Self.chartMetrics
        let (totals, loaded, goal) = await Task { @concurrent in
            let totals = await useCase.dailyActivityTotals(deviceId: deviceId, since: windowStart)
                .filter { $0.date >= windowStart }
                .sorted { $0.date < $1.date }
            var loaded: [GraphSeriesSnapshot.Metric: GraphSeriesSnapshot] = [:]
            for metric in chartMetrics {
                loaded[metric] = await graphSeries.execute(
                    deviceId: deviceId,
                    metric: metric,
                    range: range,
                    now: anchor
                )
            }
            return (totals, loaded, await goals.stepGoal(deviceId: deviceId))
        }.value
        guard !Task.isCancelled else { return }
        dailyActivity = totals
        series = loaded
        stepGoal = goal
    }

    /// Navigates to `date`, clamped to the 30-day navigation window
    /// (today at the next edge, the window start at the previous edge),
    /// and loads the day's content. A day without synced totals leaves
    /// the published state empty so the screen renders its em-dash
    /// states — never a fabricated value.
    func load(for date: Date) async {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: Date())
        selectedDate = min(max(day, navigationWindowStart), today)
        await load()
    }

    /// Shifts the selected day by `days`, clamped at the window edges,
    /// and loads the day's content.
    func shiftDay(by days: Int) async {
        guard let date = Calendar.current.date(byAdding: .day, value: days, to: selectedDate) else {
            return
        }
        await load(for: date)
    }

    // MARK: - Day navigation

    /// The start of the 30-day navigation window.
    var navigationWindowStart: Date {
        let today = Calendar.current.startOfDay(for: Date())
        return Calendar.current.date(byAdding: .day, value: -Self.navigationWindowDays, to: today) ?? today
    }

    /// Next-day is disabled at today.
    var canGoNext: Bool {
        Calendar.current.startOfDay(for: selectedDate) < Calendar.current.startOfDay(for: Date())
    }

    /// Previous-day is disabled at the window start.
    var canGoPrevious: Bool {
        Calendar.current.startOfDay(for: selectedDate) > navigationWindowStart
    }

    // MARK: - Day view derivations

    /// The selected day's activity total, or nil when the day has no
    /// synced totals.
    var selectedTotal: DailyActivityTotal? {
        let calendar = Calendar.current
        return dailyActivity.first { calendar.isDate($0.date, inSameDayAs: selectedDate) }
    }

    /// The hero value: the selected day's steps, or an em dash.
    var stepsValue: String {
        guard let steps = selectedTotal?.steps else { return "—" }
        return NumberFormatters.integer(steps)
    }

    /// The hero's takeaway against the step goal — the watch's synced
    /// goal when present, else the A8 design constant — or nil without a
    /// steps value (section 6).
    var stepsTakeaway: String? {
        guard let steps = selectedTotal?.steps else { return nil }
        let goal = stepGoal ?? ActivityGoals.steps
        if steps >= goal {
            return String(
                format: NSLocalizedString(
                    "You reached your %@ step goal.",
                    comment: "Activity detail: step goal reached"
                ),
                NumberFormatters.integer(goal)
            )
        }
        return String(
            format: NSLocalizedString(
                "%@ of your %@ step goal — %@ to go.",
                comment: "Activity detail: steps vs goal"
            ),
            NumberFormatters.integer(steps),
            NumberFormatters.integer(goal),
            NumberFormatters.integer(goal - steps)
        )
    }

    /// The StatRow active-calories cell of the selected day, or an em
    /// dash.
    var activeCaloriesValue: String {
        guard let value = selectedTotal?.activeCalories else { return "—" }
        return NumberFormatters.decimal0(value)
    }

    /// The StatRow distance cell of the selected day, or an em dash.
    var distanceValue: String {
        guard let value = selectedTotal?.distance else { return "—" }
        return NumberFormatters.distance(value)
    }

    /// The StatRow floors cell of the selected day (assumption A5:
    /// ascent in meters ÷ 3.048, the device convention), or an em dash.
    var floorsValue: String {
        guard let ascent = selectedTotal?.ascent else { return "—" }
        let floors = ascent / 3.048
        return NumberFormatters.decimal0(floors)
    }

    /// The StatRow intensive-minutes cell of the selected day (the
    /// activity-rings Exercise information), or an em dash when the
    /// day carries neither moderate nor vigorous minutes.
    var intensiveMinutesValue: String {
        guard let minutes = selectedTotal.flatMap(intensiveMinutes(for:)) else { return "—" }
        return "\(minutes)"
    }

    /// Intensive minutes of a day: moderate + vigorous, or nil when the
    /// day carries neither value.
    func intensiveMinutes(for total: DailyActivityTotal) -> Int? {
        if total.moderateMinutes == nil && total.vigorousMinutes == nil { return nil }
        return (total.moderateMinutes ?? 0) + (total.vigorousMinutes ?? 0)
    }

    // MARK: - Range card derivations

    /// The series points of one chart metric for the loaded range.
    func metricPoints(for metric: GraphSeriesSnapshot.Metric) -> [ChartPoint] {
        (series[metric]?.points ?? []).map { ChartPoint(date: $0.date, value: $0.value) }
    }

    /// The range card's value for one metric: the range's total from the
    /// snapshot (the selected day's total in the Day range, the window's
    /// total otherwise), or an em dash. Never a sum of the plotted points:
    /// in the Day range the plotted series is the cumulative curve, whose
    /// sum would inflate the total.
    func rangeTotalValue(for metric: GraphSeriesSnapshot.Metric) -> String {
        guard let total = series[metric]?.totalValue else { return "—" }
        return NumberFormatters.decimal0(total)
    }

    /// The range card's label: "Today" / "This week" / "This month" /
    /// "This year".
    var rangeLabel: String {
        switch selectedRange {
        case .day:
            return String(localized: "Today")
        case .week:
            return String(localized: "This week")
        case .month:
            return String(localized: "This month")
        case .year:
            return String(localized: "This year")
        }
    }
}
