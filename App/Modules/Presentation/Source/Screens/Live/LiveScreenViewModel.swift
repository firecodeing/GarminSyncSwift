import Domain
import Foundation
import SwiftUI

@MainActor
public final class LiveScreenViewModel: ObservableObject {
    @Published var snapshot: LiveMetricsSnapshot?
    @Published var isActive = false
    @Published var unsupportedMetrics: Set<LiveMetric> = []

    private let repository: LiveMetricsRepository
    /// Structured subscriptions to the repository streams; cancelled with
    /// the view model. Each loop body writes `@Published` state, so the
    /// tasks keep the inherited Main-actor entry.
    private var stateTasks: [Task<Void, Never>] = []

    public init(repository: LiveMetricsRepository) {
        self.repository = repository
        stateTasks.append(Task { [weak self] in
            for await value in repository.snapshot {
                self?.snapshot = value
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in repository.isActive {
                self?.isActive = value
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in repository.unsupportedMetrics {
                self?.unsupportedMetrics = value
            }
        })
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
                    tint: FieldPalette.red
                )
            ),
            (
                .steps,
                LiveMetricRow(
                    title: String(localized: "Steps"),
                    value: stepsText,
                    systemImage: "figure.walk",
                    tint: FieldPalette.green
                )
            ),
            (
                .calories,
                LiveMetricRow(
                    title: String(localized: "Total Calories"),
                    value: caloriesText,
                    systemImage: "flame.fill",
                    tint: FieldPalette.orange
                )
            ),
            (
                .calories,
                LiveMetricRow(
                    title: String(localized: "Active Calories"),
                    value: activeCaloriesText,
                    systemImage: "flame",
                    tint: FieldPalette.orange
                )
            ),
            (
                .calories,
                LiveMetricRow(
                    title: String(localized: "Passive Calories"),
                    value: passiveCaloriesText,
                    systemImage: "flame.circle.fill",
                    tint: FieldPalette.orange
                )
            ),
            (
                .floors,
                LiveMetricRow(
                    title: String(localized: "Floors"),
                    value: floorsText,
                    systemImage: "figure.stairs",
                    tint: FieldPalette.indigo
                )
            ),
            (
                .bodyBattery,
                LiveMetricRow(
                    title: String(localized: "Body Battery"),
                    value: bodyBatteryText,
                    systemImage: "battery.75",
                    tint: FieldPalette.green
                )
            ),
        ]
    }

    func start() {
        let repository = repository
        Task { @concurrent in
            await repository.start()
        }
    }

    func stop() {
        let repository = repository
        Task { @concurrent in
            await repository.stop()
        }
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
