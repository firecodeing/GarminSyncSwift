import Combine
import Foundation
import SwiftUI

@MainActor
final class LiveScreenViewModel: ObservableObject {
    @Published var snapshot: LiveMetricsSnapshot?
    @Published var isActive = false
    @Published var unsupportedMetrics: Set<LiveMetric> = []

    private let repository: LiveMetricsRepository
    private var cancellables: Set<AnyCancellable> = []

    init(repository: LiveMetricsRepository) {
        self.repository = repository
        repository.snapshot.sink { [weak self] value in
            self?.snapshot = value
        }.store(in: &cancellables)
        repository.isActive.sink { [weak self] value in
            self?.isActive = value
        }.store(in: &cancellables)
        repository.unsupportedMetrics.sink { [weak self] value in
            self?.unsupportedMetrics = value
        }.store(in: &cancellables)
    }

    var metricRows: [LiveMetricRow] {
        allRows.filter { !unsupportedMetrics.contains($0.0) }.map { $0.1 }
    }

    private var allRows: [(LiveMetric, LiveMetricRow)] {
        [
            (
                .heartRate,
                LiveMetricRow(
                    title: String(localized: "Heart Rate"),
                    value: heartRateText,
                    systemImage: "heart.fill",
                    tint: .red
                )
            ),
            (
                .steps,
                LiveMetricRow(
                    title: String(localized: "Steps"),
                    value: stepsText,
                    systemImage: "figure.walk",
                    tint: .green
                )
            ),
            (
                .calories,
                LiveMetricRow(
                    title: String(localized: "Total Calories"),
                    value: caloriesText,
                    systemImage: "flame.fill",
                    tint: .orange
                )
            ),
            (
                .calories,
                LiveMetricRow(
                    title: String(localized: "Active Calories"),
                    value: activeCaloriesText,
                    systemImage: "flame",
                    tint: .orange
                )
            ),
            (
                .calories,
                LiveMetricRow(
                    title: String(localized: "Passive Calories"),
                    value: passiveCaloriesText,
                    systemImage: "flame.circle.fill",
                    tint: .orange
                )
            ),
            (
                .floors,
                LiveMetricRow(
                    title: String(localized: "Floors"),
                    value: floorsText,
                    systemImage: "figure.stairs",
                    tint: .purple
                )
            ),
            (
                .bodyBattery,
                LiveMetricRow(
                    title: String(localized: "Body Battery"),
                    value: bodyBatteryText,
                    systemImage: "battery.75",
                    tint: .green
                )
            ),
        ]
    }

    func start() {
        repository.start()
    }

    func stop() {
        repository.stop()
    }

    private var waitingText: String {
        String(localized: "Waiting for data…")
    }

    private var heartRateText: String {
        guard let value = snapshot?.heartRate else { return waitingText }
        return String(format: NSLocalizedString("%d bpm", comment: ""), value)
    }

    private var stepsText: String {
        guard let value = snapshot?.steps else { return waitingText }
        return String(format: NSLocalizedString("%d", comment: ""), value)
    }

    private var caloriesText: String {
        guard let value = snapshot?.calories else { return waitingText }
        return String(format: NSLocalizedString("%d kcal", comment: ""), value)
    }

    private var activeCaloriesText: String {
        guard let value = snapshot?.activeCalories else { return waitingText }
        return String(format: NSLocalizedString("%d kcal", comment: ""), value)
    }

    private var passiveCaloriesText: String {
        guard let total = snapshot?.calories, let active = snapshot?.activeCalories else {
            return waitingText
        }
        return String(format: NSLocalizedString("%d kcal", comment: ""), total - active)
    }

    private var floorsText: String {
        guard let ascended = snapshot?.floorsAscended, let descended = snapshot?.floorsDescended else {
            return waitingText
        }
        return String(
            format: NSLocalizedString("%d up / %d down", comment: ""),
            ascended,
            descended
        )
    }

    private var bodyBatteryText: String {
        guard let value = snapshot?.bodyBattery else { return waitingText }
        return String(format: NSLocalizedString("%d%%", comment: ""), value)
    }
}
