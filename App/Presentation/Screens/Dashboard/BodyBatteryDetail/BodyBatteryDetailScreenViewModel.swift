import Domain
import Foundation
import SwiftUI

@MainActor
public final class BodyBatteryDetailScreenViewModel: ObservableObject {
    /// The selected day, defaulting to today. Navigation clamps it to the
    /// 30-day window.
    @Published var selectedDate = Date()
    @Published var selectedRange: GraphRange = .day
    @Published var series: GraphSeriesSnapshot?
    /// The device whose persisted data this screen renders: the connected
    /// watch, or the last known device while disconnected.
    @Published var dataDeviceId: String?

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    /// Structured subscription to the data-device stream; cancelled with
    /// the view model.
    private var stateTask: Task<Void, Never>?
    private var hasLoaded = false

    /// The day-navigation window: 30 days back.
    static let navigationWindowDays = 30

    public init(
        stateUseCase: DashboardStateUseCaseProtocol,
        graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.graphSeriesUseCase = graphSeriesUseCase
        let state = stateUseCase.execute()
        stateTask = Task { [weak self] in
            for await value in state.dataDeviceId {
                guard let self else { break }
                guard self.dataDeviceId != value else { continue }
                self.dataDeviceId = value
                if self.hasLoaded {
                    await self.load()
                }
            }
        }
    }

    /// Loads the bucketed body-battery series for the selected range. The
    /// Day range is anchored on the end of the selected day so it covers
    /// exactly that calendar day; the other ranges are rolling windows
    /// ending today. The heavy aggregation runs in a `@concurrent` task
    /// so it never occupies the Main actor.
    func load() async {
        hasLoaded = true
        guard let deviceId = dataDeviceId else {
            series = nil
            return
        }
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: selectedDate)
        let now = selectedRange == .day
            ? (calendar.date(byAdding: .day, value: 1, to: day) ?? Date())
            : Date()
        let range = selectedRange
        let graphSeries = graphSeriesUseCase
        series = await Task { @concurrent in
            await graphSeries.execute(
                deviceId: deviceId,
                metric: .bodyBattery,
                range: range,
                now: now
            )
        }.value
    }

    /// Navigates to `date`, clamped to the 30-day navigation window
    /// (today at the next edge, the window start at the previous edge),
    /// and loads the day's content. A day without synced samples leaves
    /// the published series empty so the screen renders its empty states
    /// — never a fabricated value.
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

    /// The selected day's samples as chart points (the Day range series
    /// anchored at the selected day).
    var dayPoints: [ChartPoint] {
        (series?.points ?? []).map { ChartPoint(date: $0.date, value: $0.value) }
    }

    /// The hero value: the selected day's current (last) level, or an em
    /// dash.
    var currentLevelValue: String {
        guard let last = dayPoints.last else { return "—" }
        return NumberFormatters.decimal0(last.value)
    }

    /// The hero's drain/charge badge, derived from the selected day's
    /// sample slope (first vs last sample); nil with fewer than two
    /// samples or a flat day.
    var bodyBatteryBadge: StatusBadge? {
        guard dayPoints.count >= 2, let first = dayPoints.first, let last = dayPoints.last else {
            return nil
        }
        if last.value > first.value {
            return StatusBadge(text: String(localized: "Charging"), tint: .good)
        }
        if last.value < first.value {
            return StatusBadge(text: String(localized: "Draining"), tint: .warn)
        }
        return nil
    }

    /// The hero's takeaway comparing the overnight high (the day's
    /// maximum) with the current level, or nil when the day is not
    /// draining (section 6).
    var bodyBatteryTakeaway: String? {
        guard
            dayPoints.count >= 2,
            let high = dayPoints.map(\.value).max(),
            let current = dayPoints.last?.value,
            current < high else
        {
            return nil
        }
        return String(
            format: NSLocalizedString(
                "Down from your overnight high of %d%% so far today.",
                comment: "Body battery detail: overnight high vs current"
            ),
            Int(high.rounded())
        )
    }

    var dayMinValue: String {
        dayPoints.map(\.value).min().map { NumberFormatters.decimal0($0) } ?? "—"
    }

    var dayAverageValue: String {
        let values = dayPoints.map(\.value)
        guard !values.isEmpty else { return "—" }
        return NumberFormatters.decimal0(values.reduce(0, +) / Double(values.count))
    }

    var dayMaxValue: String {
        dayPoints.map(\.value).max().map { NumberFormatters.decimal0($0) } ?? "—"
    }

    // MARK: - WEEK / MONTH / YEAR

    /// The bucketed series of the selected range as chart points.
    var rangePoints: [ChartPoint] {
        (series?.points ?? []).map { ChartPoint(date: $0.date, value: $0.value) }
    }

    /// The range card's value: the range's average level, or an em dash.
    var rangeValue: String {
        let values = rangePoints.map(\.value)
        guard !values.isEmpty else { return "—" }
        return NumberFormatters.decimal0(values.reduce(0, +) / Double(values.count))
    }

    var rangeMinValue: String {
        rangePoints.map(\.value).min().map { NumberFormatters.decimal0($0) } ?? "—"
    }

    var rangeAverageValue: String {
        rangeValue
    }

    var rangeMaxValue: String {
        rangePoints.map(\.value).max().map { NumberFormatters.decimal0($0) } ?? "—"
    }

    /// The range card's label: "This week" / "This month" / "This year".
    var rangeLabel: String {
        switch selectedRange {
        case .week:
            return String(localized: "This week")
        case .month:
            return String(localized: "This month")
        case .year:
            return String(localized: "This year")
        case .day:
            return String(localized: "Today")
        }
    }
}
