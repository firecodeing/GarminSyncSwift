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

    @Published var feedbackMessage: String?

    private let persistenceService: SyncPersistenceService?
    /// Reloads the dashboard stats after the store changes (captures the
    /// dashboard screen view model).
    private let reloadStats: () -> Void

    init(persistenceService: SyncPersistenceService?, reloadStats: @escaping () -> Void) {
        self.persistenceService = persistenceService
        self.reloadStats = reloadStats
    }

    var canInsertExampleData: Bool {
        persistenceService?.registeredDeviceId != nil
    }

    func insertExampleData() {
        guard let persistenceService else { return }
        let inserted = persistenceService.insertExampleDataForRegisteredDevice()
        reloadStats()
        feedbackMessage = inserted
            ? String(localized: "Example data inserted.")
            : String(localized: "No device is registered.")
    }

    func clearStore() {
        guard let persistenceService else { return }
        do {
            try persistenceService.clearAllData()
            reloadStats()
            feedbackMessage = String(localized: "Store cleared.")
        } catch {
            feedbackMessage = String(localized: "The store could not be cleared.")
        }
    }
}
#endif
