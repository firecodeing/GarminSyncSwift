import Combine
import Foundation

@MainActor
final class InsightsScreenViewModel: ObservableObject {
    @Published var snapshot: InsightsSnapshot?
    @Published var isLoading = false
    /// The device whose persisted data the insights render: the connected
    /// watch, or the last known device while disconnected.
    @Published var dataDeviceId: String?

    private let useCase: HealthInsightsUseCaseProtocol
    private var cancellables: Set<AnyCancellable> = []
    private var insightsTask: Task<Void, Never>?

    init(useCase: HealthInsightsUseCaseProtocol, stateUseCase: DashboardStateUseCaseProtocol) {
        self.useCase = useCase
        let state = stateUseCase.execute()
        state.dataDeviceId.sink { [weak self] value in
            guard let self else { return }
            dataDeviceId = value
            if value == nil {
                // No data device known: clear the snapshot; loading stays
                // on-demand. A disconnect alone keeps the last known id,
                // so persisted insights stay visible.
                insightsTask?.cancel()
                snapshot = nil
                isLoading = false
            }
        }.store(in: &cancellables)
    }

    /// Reloads the insights snapshot for the data device, or clears it when
    /// no data device is known. On-demand only (D3): called when the tab
    /// appears and on pull-to-refresh, never automatically.
    func load() {
        insightsTask?.cancel()
        guard let deviceId = dataDeviceId else {
            snapshot = nil
            isLoading = false
            return
        }
        isLoading = true
        insightsTask = Task { [weak self] in
            guard let self else { return }
            let snapshot = await useCase.execute(deviceId: deviceId, now: Date())
            guard !Task.isCancelled else { return }
            self.snapshot = snapshot
            self.isLoading = false
        }
    }
}
