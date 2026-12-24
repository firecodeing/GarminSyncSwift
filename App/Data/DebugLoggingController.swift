import Foundation
import GarminCore

#if DEBUG
/// Owns the debug-logging toggle behind the debug settings screen.
///
/// The GarminCore touch (`DebugLogRecorder`) lives in the Data target, which
/// legitimately depends on GarminCore; the Presentation layer only sees
/// primitives and closures, so the strict clean-architecture split holds.
/// Every `UserDefaults` write for the toggle happens here, in one place.
public final class DebugLoggingController {
    /// Whether debug logging is enabled. Setting it updates both the
    /// recorder and the persisted value, so the toggle survives relaunches.
    public var isEnabled: Bool {
        get { DebugLogRecorder.shared.isEnabled }
        set {
            DebugLogRecorder.shared.isEnabled = newValue
            UserDefaults.standard.set(newValue, forKey: DebugLogRecorder.enabledDefaultsKey)
        }
    }

    public init() {
        // Launch-time restore: reapply the persisted toggle so a debug
        // session switched on before a rebuild or relaunch stays active.
        DebugLogRecorder.shared.isEnabled = UserDefaults.standard.bool(
            forKey: DebugLogRecorder.enabledDefaultsKey
        )
    }
}
#endif
