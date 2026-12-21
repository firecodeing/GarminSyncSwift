import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct LegacySyncFlushSettingsStoreTests {
    @Test
    func defaultsToFalseWhenKeyIsAbsent() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = LegacySyncFlushSettingsStore(defaults: defaults)

        // Default OFF: some watch firmwares freeze on the legacy sync
        // request (Gadgetbridge #6700); the sync starts with the direct V2
        // file list unless the user enables the toggle in Settings → Sync.
        #expect(store.legacySyncFlushEnabled == false)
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
