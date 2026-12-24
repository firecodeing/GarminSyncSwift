import Domain
import Foundation
import SwiftUI

@MainActor
public final class BodyBatteryDetailScreenViewModel: ObservableObject {
    @Published var selectedRange: GraphRange = .day
    @Published var series: GraphSeriesSnapshot?
    @Published var currentLevel: Int?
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

    /// Loads the current body-battery level and the bucketed series for
    /// the selected range. The heavy aggregation runs in a `@concurrent`
    /// task so it never occupies the Main actor.
    func load() async {
        hasLoaded = true
        guard let deviceId = dataDeviceId else {
            currentLevel = nil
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
                metric: .bodyBattery,
                range: range,
                now: Date()
            )
            return (snapshot, loaded)
        }.value
        guard !Task.isCancelled else { return }
        currentLevel = snapshot.bodyBattery.currentLevel
        series = loaded
    }

    var chartPoints: [InspectableLineChart.LinePoint] {
        (series?.points ?? []).map {
            InspectableLineChart.LinePoint(timestamp: $0.date, value: $0.value)
        }
    }
}
