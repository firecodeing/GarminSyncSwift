#if DEBUG
import Foundation
import GarminCore
import Testing
@testable import Data

@Suite(.serialized)
struct DebugLoggingControllerTests {
    @Test
    func initRestoresPersistedValueIntoRecorder() {
        withSavedState {
            UserDefaults.standard.set(true, forKey: DebugLogRecorder.enabledDefaultsKey)
            DebugLogRecorder.shared.isEnabled = false

            let controller = DebugLoggingController()

            #expect(controller.isEnabled)
            #expect(DebugLogRecorder.shared.isEnabled)
        }
    }

    @Test
    func setterUpdatesRecorderAndPersistedValue() {
        withSavedState {
            let controller = DebugLoggingController()

            controller.isEnabled = true

            #expect(DebugLogRecorder.shared.isEnabled)
            #expect(UserDefaults.standard.bool(forKey: DebugLogRecorder.enabledDefaultsKey))

            controller.isEnabled = false

            #expect(!DebugLogRecorder.shared.isEnabled)
            #expect(!UserDefaults.standard.bool(forKey: DebugLogRecorder.enabledDefaultsKey))
        }
    }

    /// Saves the shared recorder state and the persisted toggle value, then
    /// restores both afterwards so the serialized suite never leaks state
    /// into other tests or the test host app.
    private func withSavedState(_ body: () -> Void) {
        let defaults = UserDefaults.standard
        let priorPersisted = defaults.object(forKey: DebugLogRecorder.enabledDefaultsKey)
        let priorEnabled = DebugLogRecorder.shared.isEnabled
        defer {
            if let priorPersisted {
                defaults.set(priorPersisted, forKey: DebugLogRecorder.enabledDefaultsKey)
            } else {
                defaults.removeObject(forKey: DebugLogRecorder.enabledDefaultsKey)
            }
            DebugLogRecorder.shared.isEnabled = priorEnabled
        }
        body()
    }
}
#endif
