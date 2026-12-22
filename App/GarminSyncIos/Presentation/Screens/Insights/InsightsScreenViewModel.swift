import Foundation

@MainActor
final class InsightsScreenViewModel: ObservableObject {
    @Published var snapshot: InsightsSnapshot?
    @Published var isLoading = false
    /// The device whose persisted data the insights render: the connected
    /// watch, or the last known device while disconnected.
    @Published var dataDeviceId: String?

    private let useCase: HealthInsightsUseCaseProtocol
    /// Structured subscription to the data-device stream; cancelled with
    /// the view model. The loop body writes `@Published` state, so the
    /// task keeps the inherited Main-actor entry.
    private var stateTask: Task<Void, Never>?
    private var insightsTask: Task<Void, Never>?

    init(useCase: HealthInsightsUseCaseProtocol, stateUseCase: DashboardStateUseCaseProtocol) {
        self.useCase = useCase
        let state = stateUseCase.execute()
        stateTask = Task { [weak self] in
            for await value in state.dataDeviceId {
                guard let self else { break }
                self.dataDeviceId = value
                if value == nil {
                    // No data device known: clear the snapshot; loading stays
                    // on-demand. A disconnect alone keeps the last known id,
                    // so persisted insights stay visible.
                    self.insightsTask?.cancel()
                    self.snapshot = nil
                    self.isLoading = false
                }
            }
        }
    }

    /// Reloads the insights snapshot for the data device, or clears it when
    /// no data device is known. On-demand only (D3): called when the tab
    /// appears and on pull-to-refresh, never automatically. The 30-day
    /// aggregation runs in a `@concurrent` task and hops back via
    /// `MainActor.run` only for the UI-owned `@Published` mutation.
    func load() {
        insightsTask?.cancel()
        guard let deviceId = dataDeviceId else {
            snapshot = nil
            isLoading = false
            return
        }
        isLoading = true
        let useCase = useCase
        insightsTask = Task { @concurrent in
            let snapshot = await useCase.execute(deviceId: deviceId, now: Date())
            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled else { return }
                self.snapshot = snapshot
                self.isLoading = false
            }
        }
    }
}
