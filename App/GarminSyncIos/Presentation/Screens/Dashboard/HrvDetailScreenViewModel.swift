import Combine
import Foundation
import SwiftUI

@MainActor
final class HrvDetailScreenViewModel: ObservableObject {
    @Published var selectedRange: GraphRange = .day
    @Published var series: GraphSeriesSnapshot?
    @Published var hrvSummary: MyDayStatsSnapshot.HrvSummary?
    @Published var connectedDevice: GarminDevice?

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let myDayStatsUseCase: MyDayStatsUseCaseProtocol
    private let graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    private var cancellables: Set<AnyCancellable> = []
    private var hasLoaded = false

    init(
        stateUseCase: DashboardStateUseCaseProtocol,
        myDayStatsUseCase: MyDayStatsUseCaseProtocol,
        graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.myDayStatsUseCase = myDayStatsUseCase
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

    /// Loads the HRV summary and the bucketed trend series for the
    /// selected range.
    func load() async {
        hasLoaded = true
        guard let device = connectedDevice else {
            hrvSummary = nil
            series = nil
            return
        }
        let deviceId = device.id.uuidString
        let snapshot = await myDayStatsUseCase.execute(deviceId: deviceId, now: Date())
        let loaded = await graphSeriesUseCase.execute(
            deviceId: deviceId,
            metric: .hrv,
            range: selectedRange,
            now: Date()
        )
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
