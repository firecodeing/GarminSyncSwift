import Combine
import Foundation

@MainActor
final class LiveViewModel: ObservableObject {
    @Published var snapshot: LiveMetricsSnapshot?
    @Published var isActive = false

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
    }

    var metricRows: [LiveMetricRow] {
        [
            LiveMetricRow(
                title: String(localized: "Heart Rate"),
                value: heartRateText,
                systemImage: "heart.fill"
            ),
            LiveMetricRow(
                title: String(localized: "Steps"),
                value: stepsText,
                systemImage: "figure.walk"
            ),
            LiveMetricRow(
                title: String(localized: "Calories"),
                value: caloriesText,
                systemImage: "flame.fill"
            ),
            LiveMetricRow(
                title: String(localized: "Floors"),
                value: floorsText,
                systemImage: "figure.stairs"
            ),
            LiveMetricRow(
                title: String(localized: "Body Battery"),
                value: bodyBatteryText,
                systemImage: "battery.75"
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
