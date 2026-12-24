import Foundation
import os
import Persistence
import SQLiteData

/// Resolves and opens the SQLite store shared with the app through the App
/// Group container (A4): both processes open
/// `<containerURL(forSecurityApplicationGroupIdentifier: "group.com.garminsync.shared")>/persistence.sqlite`,
/// so the widget recomputes readiness from the same rows the app persists
/// (D1, R3.1).
///
/// Any failure — the container URL unavailable or the database cannot be
/// opened — is logged with `os.log` and swallowed into `nil`, so the widget
/// renders its placeholder instead of a score or a crash (A11).
enum SharedStore {
    /// The App Group identifier carried by both targets' entitlements (A1).
    static let appGroupIdentifier = "group.com.garminsync.shared"

    /// The shared database URL, or nil when the App Group container is
    /// unavailable.
    static func databaseURL() -> URL? {
        guard
            let container = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: appGroupIdentifier
            ) else
        {
            os_log(.error, "SharedStore: App Group container unavailable")
            return nil
        }
        return container.appendingPathComponent("persistence.sqlite")
    }

    /// Opens the shared store with the same configuration the app uses
    /// (WAL journal mode + retry busy mode for file-backed queues, A5), or
    /// nil on any failure (A11).
    static func openQueue() -> DatabaseQueue? {
        guard let url = databaseURL() else { return nil }
        do {
            return try PersistenceDatabase.makeQueue(path: url.path)
        } catch {
            os_log(.error, "SharedStore: cannot open shared database: %{public}@", error.localizedDescription)
            return nil
        }
    }
}
