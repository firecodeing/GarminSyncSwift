import SwiftUI
import UIKit

/// Hosts a view controller so we can walk up to the enclosing
/// `UINavigationController` and make its bar fully transparent. SwiftUI's
/// `.toolbarBackground` does not reliably clear the large title area, so the
/// standard, compact and scroll-edge bar appearances are configured directly.
struct TransparentNavigationBar: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController {
        UIViewController()
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        // Deferred so the view controller hierarchy is fully attached.
        DispatchQueue.main.async {
            TransparentNavigationBar.applyTransparentAppearance(inHierarchyOf: uiViewController)
        }
    }

    private static func applyTransparentAppearance(inHierarchyOf viewController: UIViewController) {
        var responder = viewController.parent
        while let parent = responder {
            if let navigationController = parent as? UINavigationController {
                let appearance = UINavigationBarAppearance()
                appearance.configureWithTransparentBackground()
                appearance.shadowColor = .clear
                navigationController.navigationBar.standardAppearance = appearance
                navigationController.navigationBar.compactAppearance = appearance
                navigationController.navigationBar.scrollEdgeAppearance = appearance
                return
            }
            responder = parent.parent
        }
    }
}

extension View {
    /// Makes the enclosing navigation bar transparent, including behind the
    /// large title, so a page background gradient shows through to the top of
    /// the screen.
    func transparentNavigationBar() -> some View {
        background(TransparentNavigationBar())
    }
}
