import Domain
import Foundation
import SwiftUI

@MainActor
public final class HrvDetailScreenViewModel: ObservableObject {
    @Published var selectedRange: GraphRange = .day
    @Published var series: GraphSeriesSnapshot?
    @Published var hrvSummary: MyDayStatsSnapshot.HrvSummary?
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

    /// Loads the HRV summary and the bucketed trend series for the
    /// selected range. The heavy aggregation runs in a `@concurrent` task
    /// so it never occupies the Main actor.
    func load() async {
        hasLoaded = true
        guard let deviceId = dataDeviceId else {
            hrvSummary = nil
            series = nil
            return
        }
        let range = selectedRange
        let myDayStats = myDayStatsUseCase
        let graphSeries = graphSeriesUseCase
        let (snapshot, loaded) = await Task { @concurrent in
            let snapshot = await myDayStats.execute(deviceId: deviceId, now: Date())
            let loaded = await graphSeries.execute(
                deviceId: deviceId,
                metric: .hrv,
                range: range,
                now: Date()
            )
            return (snapshot, loaded)
        }.value
        guard !Task.isCancelled else { return }
        hrvSummary = snapshot.hrv.summary
        series = loaded
    }

    var chartPoints: [InspectableLineChart.LinePoint] {
        (series?.points ?? []).map {
            InspectableLineChart.LinePoint(timestamp: $0.date, value: $0.value)
        }
    }

    /// The persisted baseline balanced range as the chart's reference band,
    /// from the loaded series' summary (falling back to the snapshot slice).
    var referenceBand: (lower: Double, upper: Double)? {
        let summary = series?.hrvSummary ?? hrvSummary
        guard let lower = summary?.baselineBalancedLower, let upper = summary?.baselineBalancedUpper else {
            return nil
        }
        return (lower: lower, upper: upper)
    }
}
