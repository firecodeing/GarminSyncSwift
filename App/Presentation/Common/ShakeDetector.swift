import SwiftUI
import UIKit

#if DEBUG
/// Debug-only device-shake bridge.
///
/// Embed in the root view to receive ``shakeNotification`` whenever the
/// device is shaken, so the debug menu can be opened modally from any
/// screen, including the setup/scan screen.
struct ShakeDetector: UIViewControllerRepresentable {
    /// Posted on the default notification center when the device is shaken.
    static let shakeNotification = Notification.Name("GarminSyncDebugShake")

    func makeUIViewController(context: Context) -> UIViewController {
        ShakeViewController()
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

/// Forwards device motion to the ``ShakeDetector`` shake notification.
private final class ShakeViewController: UIViewController {
    override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        guard motion == .motionShake else { return }
        NotificationCenter.default.post(name: ShakeDetector.shakeNotification, object: nil)
    }
}
#endif
