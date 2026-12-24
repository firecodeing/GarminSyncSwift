import Domain
import Foundation
import SwiftUI

@MainActor
public final class HeartRateDetailScreenViewModel: ObservableObject {
    @Published var selectedRange: GraphRange = .day
    @Published var series: GraphSeriesSnapshot?
    @Published var sampleDate: Date?
    /// The most recent heart-rate sample value, for the hero metric.
    @Published var latestHeartRate: Int?
    /// The device whose persisted data this screen renders: the connected
    /// watch, or the last known device while disconnected.
    @Published var dataDeviceId: String?

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let healthStatsUseCase: DashboardHealthStatsUseCaseProtocol
    private let graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    /// Structured subscription to the data-device stream; cancelled with
    /// the view model.
    private var stateTask: Task<Void, Never>?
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

    /// Loads the latest heart-rate sample date and the bucketed series for
    /// the selected range. The heavy aggregation runs in a `@concurrent`
    /// task so it never occupies the Main actor.
    func load() async {
        hasLoaded = true
        guard let deviceId = dataDeviceId else {
            sampleDate = nil
            latestHeartRate = nil
            series = nil
            return
        }
        let range = selectedRange
        let healthStats = healthStatsUseCase
        let graphSeries = graphSeriesUseCase
        let (snapshot, loaded) = await Task { @concurrent in
            let snapshot = await healthStats.execute(deviceId: deviceId, now: Date())
            let loaded = await graphSeries.execute(
                deviceId: deviceId,
                metric: .heartRate,
                range: range,
                now: Date()
            )
            return (snapshot, loaded)
        }.value
        guard !Task.isCancelled else { return }
        sampleDate = snapshot.lastHeartRate?.timestamp
        latestHeartRate = snapshot.lastHeartRate?.heartRate
        series = loaded
    }

    var chartPoints: [InspectableLineChart.LinePoint] {
        (series?.points ?? []).map {
            InspectableLineChart.LinePoint(timestamp: $0.date, value: $0.value)
        }
    }

    var sampleDateText: String? {
        sampleDate.map { DateFormatters.shortDateTime($0) }
    }
}
