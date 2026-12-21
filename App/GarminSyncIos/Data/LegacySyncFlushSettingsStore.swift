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
            // Default true, matching Android's PREF_GARMIN_LEGACY_SYNC_FLUSH.
            defaults.object(forKey: Self.legacySyncFlushKey) as? Bool ?? true
        }
        set {
            defaults.set(newValue, forKey: Self.legacySyncFlushKey)
        }
    }
}
