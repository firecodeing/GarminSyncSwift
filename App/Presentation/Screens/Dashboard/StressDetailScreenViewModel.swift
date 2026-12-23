import Domain
import Foundation
import SwiftUI

/// Everything derived for one day from its stress samples.
struct DayStats {
    let averageScore: Int?
    let restDuration: TimeInterval
    let lowDuration: TimeInterval
    let mediumDuration: TimeInterval
    let highDuration: TimeInterval
    let unmeasurableDuration: TimeInterval
}

@MainActor
public final class StressDetailScreenViewModel: ObservableObject {
    @Published var selectedDate = Date()
    @Published var selectedRange: GraphRange = .day
    @Published var series: GraphSeriesSnapshot?
    @Published var stressSamples: [MyDayStatsSnapshot.StressPoint] = []
    /// The device whose persisted data this screen renders: the connected
    /// watch, or the last known device while disconnected.
    @Published var dataDeviceId: String?

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let myDayStatsUseCase: MyDayStatsUseCaseProtocol
    private let graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    /// Structured subscription to the data-device stream; cancelled with
    /// the view model.
    private var stateTask: Task<Void, Never>?
    private var hasLoaded = false

    public init(
        stateUseCase: DashboardStateUseCaseProtocol,
        myDayStatsUseCase: MyDayStatsUseCaseProtocol,
        graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.myDayStatsUseCase = myDayStatsUseCase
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

    /// Loads the stress samples of the navigation window and the bucketed
    /// series for the selected range, anchored on the end of the navigated
    /// day so the Day range covers exactly the selected calendar day. The
    /// heavy aggregation runs in a `@concurrent` task so it never occupies
    /// the Main actor.
    func load() async {
        hasLoaded = true
        guard let deviceId = dataDeviceId else {
            stressSamples = []
            series = nil
            return
        }
        let range = selectedRange
        let myDayStats = myDayStatsUseCase
        let graphSeries = graphSeriesUseCase
        let day = Calendar.current.startOfDay(for: selectedDate)
        let now = Calendar.current.date(byAdding: .day, value: 1, to: day) ?? Date()
        let (snapshot, loaded) = await Task { @concurrent in
            let snapshot = await myDayStats.execute(deviceId: deviceId, now: Date())
            let loaded = await graphSeries.execute(
                deviceId: deviceId,
                metric: .stress,
                range: range,
                now: now
            )
            return (snapshot, loaded)
        }.value
        guard !Task.isCancelled else { return }
        stressSamples = snapshot.stress.samples
        series = loaded
    }

    func shiftDay(by days: Int) {
        selectedDate = Calendar.current.date(byAdding: .day, value: days, to: selectedDate) ?? selectedDate
    }

    var dateTitle: String {
        DateFormatters.dayTitle(selectedDate)
    }

    // MARK: - Derivation (Garmin ranges: Rest 0-25, Low 26-50, Medium 51-75, High 76-100)

    /// Derives everything for one day from its samples: each sample covers
    /// the time until the next sample (the last sample covers 5 minutes);
    /// coverage longer than 15 minutes is unmeasurable time.
    func deriveDayStats(samples: [MyDayStatsSnapshot.StressPoint]) -> DayStats {
        var restDuration = 0.0
        var lowDuration = 0.0
        var mediumDuration = 0.0
        var highDuration = 0.0
        var unmeasurableDuration = 0.0
        for (index, sample) in samples.enumerated() {
            let coverage: TimeInterval
            if index + 1 < samples.count {
                coverage = samples[index + 1].timestamp.timeIntervalSince(sample.timestamp)
            } else {
                coverage = 5 * 60
            }
            if coverage > 15 * 60 {
                unmeasurableDuration += coverage
                continue
            }
            switch sample.value {
            case ...25:
                restDuration += coverage
            case 26...50:
                lowDuration += coverage
            case 51...75:
                mediumDuration += coverage
            default:
                highDuration += coverage
            }
        }
        let averageScore = samples.isEmpty
            ? nil
            : Int((Double(samples.reduce(0) { $0 + $1.value }) / Double(samples.count)).rounded())
        return DayStats(
            averageScore: averageScore,
            restDuration: restDuration,
            lowDuration: lowDuration,
            mediumDuration: mediumDuration,
            highDuration: highDuration,
            unmeasurableDuration: unmeasurableDuration
        )
    }

    func samples(for date: Date) -> [MyDayStatsSnapshot.StressPoint] {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: date)
        let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        return stressSamples.filter { $0.timestamp >= day && $0.timestamp < nextDay }
    }

    func summarySentence(restDuration: TimeInterval) -> String {
        let minutes = restDuration / 60
        if minutes < 30 {
            return String(localized: "You had almost no restful moments on this day…")
        }
        if minutes < 120 {
            return String(localized: "You had some restful moments on this day.")
        }
        return String(localized: "You had plenty of restful moments on this day.")
    }

    /// Timeline bars of the loaded range. Day bars are color-coded by the
    /// Garmin stress category and labeled with their hour ("13h"); the
    /// other ranges use the default tint.
    var timelinePoints: [InspectableBarChart.BarPoint] {
        (series?.points ?? []).map { point in
            if selectedRange == .day {
                return InspectableBarChart.BarPoint(
                    day: point.date,
                    value: point.value,
                    tint: StressCategoryMapper.color(for: Int(point.value.rounded())),
                    label: DateFormatters.hourLabel(point.date)
                )
            }
            return InspectableBarChart.BarPoint(day: point.date, value: point.value)
        }
    }

    /// Activity marker dates of the loaded window, for the timeline dots.
    var timelineMarkers: [Date] {
        (series?.markers ?? []).map(\.date)
    }
}
