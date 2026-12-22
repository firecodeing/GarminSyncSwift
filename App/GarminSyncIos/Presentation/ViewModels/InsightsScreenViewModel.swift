import Combine
import Foundation

@MainActor
final class InsightsScreenViewModel: ObservableObject {
    @Published var snapshot: InsightsSnapshot?
    @Published var isLoading = false
    @Published var connectedDevice: GarminDevice?

    private let useCase: HealthInsightsUseCaseProtocol
    private var cancellables: Set<AnyCancellable> = []
    private var insightsTask: Task<Void, Never>?

    init(useCase: HealthInsightsUseCaseProtocol, stateUseCase: DashboardStateUseCaseProtocol) {
        self.useCase = useCase
        let state = stateUseCase.execute()
        state.connectedDevice.sink { [weak self] device in
            self?.connectedDevice = device
            if device == nil {
                // Disconnected: clear the snapshot; loading stays on-demand.
                self?.insightsTask?.cancel()
                self?.snapshot = nil
                self?.isLoading = false
            }
        }.store(in: &cancellables)
    }

    /// Reloads the insights snapshot for the connected device, or clears it
    /// when no device is connected. On-demand only (D3): called when the tab
    /// appears and on pull-to-refresh, never automatically.
    func load() {
        insightsTask?.cancel()
        guard let device = connectedDevice else {
            snapshot = nil
            isLoading = false
            return
        }
        isLoading = true
        let deviceId = device.id.uuidString
        insightsTask = Task { [weak self] in
            guard let self else { return }
            let snapshot = await useCase.execute(deviceId: deviceId, now: Date())
            guard !Task.isCancelled else { return }
            self.snapshot = snapshot
            self.isLoading = false
        }
    }
}
