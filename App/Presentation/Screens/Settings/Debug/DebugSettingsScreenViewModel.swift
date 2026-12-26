import Domain
import Foundation

#if DEBUG
@MainActor
public final class DebugSettingsScreenViewModel: ObservableObject {
    @Published var feedbackMessage: String?
    /// Whether the registered device is known; loaded asynchronously because
    /// the registration read hops to the persistence owner.
    @Published private(set) var canInsertExampleData = false
    /// Whether debug logging is enabled. Every change is forwarded through
    /// the injected closure, which persists and applies it in the Data
    /// layer — Presentation stays free of GarminCore and Data imports.
    @Published var debugLoggingEnabled: Bool {
        didSet { onDebugLoggingChanged(debugLoggingEnabled) }
    }

    private let persistenceService: (any DebugDataStore)?
    /// Reloads the dashboard stats after the store changes (captures the
    /// dashboard screen view model).
    private let reloadStats: () -> Void
    /// Applies and persists a debug-logging change (injected by the
    /// composition root).
    private let onDebugLoggingChanged: (Bool) -> Void
    /// Structured load of `canInsertExampleData`; cancelled with the view
    /// model. Its prefix reads Main-actor state, so it keeps the inherited
    /// Main-actor entry.
    private var stateTask: Task<Void, Never>?

    public init(
        persistenceService: (any DebugDataStore)?,
        reloadStats: @escaping () -> Void,
        debugLoggingEnabled: Bool,
        onDebugLoggingChanged: @escaping (Bool) -> Void
    ) {
        self.persistenceService = persistenceService
        self.reloadStats = reloadStats
        self.onDebugLoggingChanged = onDebugLoggingChanged
        self.debugLoggingEnabled = debugLoggingEnabled
        stateTask = Task { [weak self] in
            guard let self, let service = persistenceService else { return }
            // The persistence owner is an actor: the await hops off the
            // Main actor and the light registration read runs there.
            self.canInsertExampleData = await service.registeredDeviceId != nil
        }
    }

    func insertExampleData() async {
        guard let persistenceService else { return }
        // The persistence owner is an actor: the insert runs there, never
        // on the Main actor.
        let inserted = await persistenceService.insertExampleDataForRegisteredDevice(now: Date())
        reloadStats()
        feedbackMessage = inserted
            ? String(localized: "Example data inserted.")
            : String(localized: "No device is registered.")
        canInsertExampleData = await persistenceService.registeredDeviceId != nil
    }

    func clearStore() async {
        guard let persistenceService else { return }
        do {
            try await persistenceService.clearAllData()
            reloadStats()
            feedbackMessage = String(localized: "Store cleared.")
        } catch {
            feedbackMessage = String(localized: "The store could not be cleared.")
        }
    }
}
#endif
