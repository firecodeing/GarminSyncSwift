import SwiftUI

extension View {
    /// Transparent navigation bar on every OS version. On iOS 26+ the bar's
    /// material is removed but the title and toolbar items keep their
    /// automatic Liquid Glass. On earlier versions the bar background is hidden.
    func transparentNavigationBar() -> some View {
        modifier(TransparentNavigationBarModifier())
    }
}

private struct TransparentNavigationBarModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        } else {
            content.toolbarBackground(.hidden, for: .navigationBar)
        }
    }
}
