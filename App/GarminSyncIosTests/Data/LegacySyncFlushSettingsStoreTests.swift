import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct LegacySyncFlushSettingsStoreTests {
    @Test
    func defaultsToTrueWhenKeyIsAbsent() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = LegacySyncFlushSettingsStore(defaults: defaults)

        // Matches Android's PREF_GARMIN_LEGACY_SYNC_FLUSH default.
        #expect(store.legacySyncFlushEnabled == true)
    }

    @Test
    func setAndGetRoundTrips() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = LegacySyncFlushSettingsStore(defaults: defaults)

        store.legacySyncFlushEnabled = false
        #expect(store.legacySyncFlushEnabled == false)
        #expect(defaults.object(forKey: "legacySyncFlushEnabled") as? Bool == false)

        store.legacySyncFlushEnabled = true
        #expect(store.legacySyncFlushEnabled == true)
    }

    private func makeDefaults() -> (UserDefaults, String) {
        let suiteName = "LegacySyncFlushSettingsStoreTests-\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            Issue.record("Could not create test UserDefaults suite")
            return (.standard, suiteName)
        }
        return (defaults, suiteName)
    }
}
