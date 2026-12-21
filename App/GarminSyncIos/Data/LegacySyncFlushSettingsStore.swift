import Foundation

@MainActor
final class LegacySyncFlushSettingsStore: LegacySyncFlushSettingsRepository {
    private static let legacySyncFlushKey = "legacySyncFlushEnabled"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var legacySyncFlushEnabled: Bool {
        get {
            // Default OFF: some watch firmwares freeze on the legacy sync
            // request (Gadgetbridge #6700), stalling the sync before the V2
            // file list. Users can enable the legacy sequence via the toggle
            // in Settings → Sync.
            defaults.object(forKey: Self.legacySyncFlushKey) as? Bool ?? false
        }
        set {
            defaults.set(newValue, forKey: Self.legacySyncFlushKey)
        }
    }
}
