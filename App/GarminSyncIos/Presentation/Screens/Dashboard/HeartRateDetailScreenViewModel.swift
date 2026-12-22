import Combine
import Foundation
import SwiftUI

@MainActor
final class HeartRateDetailScreenViewModel: ObservableObject {
    @Published var selectedRange: GraphRange = .day
    @Published var series: GraphSeriesSnapshot?
    @Published var sampleDate: Date?
    /// The device whose persisted data this screen renders: the connected
    /// watch, or the last known device while disconnected.
    @Published var dataDeviceId: String?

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
    }

    /// Loads the latest heart-rate sample date and the bucketed series for
    /// the selected range.
    func load() async {
        hasLoaded = true
        guard let deviceId = dataDeviceId else {
            sampleDate = nil
            series = nil
            return
        }
        let snapshot = await healthStatsUseCase.execute(deviceId: deviceId, now: Date())
        let loaded = await graphSeriesUseCase.execute(
            deviceId: deviceId,
            metric: .heartRate,
            range: selectedRange,
            now: Date()
        )
        guard !Task.isCancelled else { return }
        sampleDate = snapshot.lastHeartRate?.timestamp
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
