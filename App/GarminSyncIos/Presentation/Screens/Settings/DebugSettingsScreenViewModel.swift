import Foundation
import GarminCore

#if DEBUG
@MainActor
final class DebugSettingsScreenViewModel: ObservableObject {
    @Published var debugLoggingEnabled = UserDefaults.standard.bool(
        forKey: DebugLogRecorder.enabledDefaultsKey
    ) {
        didSet {
            DebugLogRecorder.shared.isEnabled = debugLoggingEnabled
            UserDefaults.standard.set(debugLoggingEnabled, forKey: DebugLogRecorder.enabledDefaultsKey)
        }
    }

    /// Whether to send a device-information reply to the watch. When enabled,
    /// generic (anonymized) identity data is sent instead of the real device
    /// identity, for privacy.
    @Published var deviceInfoReplyEnabled = UserDefaults.standard.object(
        forKey: "deviceInfoReplyEnabled"
    ) as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(deviceInfoReplyEnabled, forKey: "deviceInfoReplyEnabled")
        }
    }

    @Published var feedbackMessage: String?
    /// Whether the registered device is known; loaded asynchronously because
    /// the registration read hops to the persistence owner.
    @Published private(set) var canInsertExampleData = false

    private let persistenceService: SyncPersistenceService?
    /// Reloads the dashboard stats after the store changes (captures the
    /// dashboard screen view model).
    private let reloadStats: () -> Void
    /// Structured load of `canInsertExampleData`; cancelled with the view
    /// model. Its prefix reads Main-actor state, so it keeps the inherited
    /// Main-actor entry.
    private var stateTask: Task<Void, Never>?

    init(persistenceService: SyncPersistenceService?, reloadStats: @escaping () -> Void) {
        self.persistenceService = persistenceService
        self.reloadStats = reloadStats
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
        let inserted = await persistenceService.insertExampleDataForRegisteredDevice()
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
