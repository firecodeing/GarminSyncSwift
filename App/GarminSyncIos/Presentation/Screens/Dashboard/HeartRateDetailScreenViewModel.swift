import Combine
import Foundation
import SwiftUI

@MainActor
final class HeartRateDetailScreenViewModel: ObservableObject {
    @Published var selectedRange: GraphRange = .day
    @Published var series: GraphSeriesSnapshot?
    @Published var sampleDate: Date?
    @Published var connectedDevice: GarminDevice?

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
        state.connectedDevice.sink { [weak self] value in
            guard let self else { return }
            connectedDevice = value
            if hasLoaded {
                Task { await load() }
            }
        }.store(in: &cancellables)
    }

    /// Loads the latest heart-rate sample date and the bucketed series for
    /// the selected range.
    func load() async {
        hasLoaded = true
        guard let device = connectedDevice else {
            sampleDate = nil
            series = nil
            return
        }
        let deviceId = device.id.uuidString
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
