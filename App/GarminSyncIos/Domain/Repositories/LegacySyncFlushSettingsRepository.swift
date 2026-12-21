import Combine
import Foundation

// sourcery: AutoMockable
@MainActor
protocol LegacySyncFlushSettingsRepository: AnyObject {
    /// Whether the legacy GFDI sync flush runs before the V2 file list
    /// request (Android `PREF_GARMIN_LEGACY_SYNC_FLUSH`). The app default is
    /// OFF: some watch firmwares freeze on the legacy sync request
    /// (Gadgetbridge #6700).
    var legacySyncFlushEnabled: Bool { get set }
}
