import SwiftUI
import UIKit

/// The custom navigation row of the two mocked detail screens (HTML
/// `.navrow`): a back affordance — chevron plus the localized "Summary"
/// label in the `ready` accent at 15 pt semibold — on the left, the
/// centered screen title in `screenTitle`, and an optional trailing
/// slot (the Heart Rate live chip). The owning screen hides the native
/// navigation bar; the back button pops the stack and the interactive
/// swipe-back gesture is preserved — the row re-arms UIKit's pop
/// gesture, which hiding the bar disables, through
/// `InteractivePopGestureEnabler` (plan sections 2 and 9).
struct DetailNavRow<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.dismiss) private var dismiss

    init(title: String, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                HStack(spacing: 2) {
                    Image(systemName: "chevron.left")
                    Text(String(localized: "Summary"))
                }
                .font(VitalType.metric)
                .foregroundStyle(VitalPalette.ready)
            }
            .accessibilityLabel(String(localized: "Back to Summary"))
            Spacer()
            Text(title)
                .font(VitalType.screenTitle)
                .tracking(VitalType.displayTracking(forSize: 24))
                .foregroundStyle(VitalPalette.ink)
            Spacer()
            trailing()
        }
        .background(InteractivePopGestureEnabler())
    }
}

/// Keeps UIKit's interactive pop gesture working while the native
/// navigation bar is hidden (plan sections 2 and 9): hiding the bar
/// disables the navigation stack's `interactivePopGestureRecognizer`,
/// so this representable re-arms the system gesture with a delegate
/// that lets its edge-swipe transition begin whenever a screen sits
/// above the stack root — and never at the root, where a begin would
/// freeze the stack. When the screen leaves the hierarchy, the
/// coordinator restores the delegate the gesture had before, so the
/// stack below keeps its system behavior. Used only as the background
/// of `DetailNavRow`.
struct InteractivePopGestureEnabler: UIViewControllerRepresentable {
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        // The host joins the navigation stack around this pass, so the
        // attach retries once the view is in the hierarchy.
        DispatchQueue.main.async {
            context.coordinator.attach(to: controller)
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        context.coordinator.attach(to: uiViewController)
    }

    static func dismantleUIViewController(
        _ uiViewController: UIViewController,
        coordinator: Coordinator
    ) {
        coordinator.restore()
    }

    /// Owns the pop gesture's delegate while the screen is on the
    /// stack; `UIGestureRecognizer.delegate` is weak, so the coordinator
    /// stays alive as the representable's coordinator.
    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private var attached = false
        private weak var navigationController: UINavigationController?
        private weak var previousDelegate: UIGestureRecognizerDelegate?

        /// Installs the coordinator as the pop gesture's delegate, once
        /// only, when the host controller has joined a navigation stack.
        func attach(to controller: UIViewController) {
            guard !attached, let navigationController = controller.navigationController else { return }
            attached = true
            self.navigationController = navigationController
            if let gesture = navigationController.interactivePopGestureRecognizer {
                previousDelegate = gesture.delegate
                gesture.delegate = self
                gesture.isEnabled = true
            }
        }

        /// Restores the delegate the gesture had before attaching.
        func restore() {
            if let gesture = navigationController?.interactivePopGestureRecognizer, gesture.delegate === self {
                gesture.delegate = previousDelegate
            }
            attached = false
            navigationController = nil
            previousDelegate = nil
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            // The edge swipe pops only above the stack root — never at
            // the root, where the system gesture would stall.
            (navigationController?.viewControllers.count ?? 0) > 1
        }
    }
}
