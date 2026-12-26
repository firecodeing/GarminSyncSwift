import SwiftUI

extension View {
    /// Shared prominent button style: Liquid Glass on iOS 26+, the
    /// borderedProminent fallback on earlier versions.
    func prominentGlassButtonStyle() -> some View {
        modifier(ProminentGlassButtonStyleModifier())
    }
}

private struct ProminentGlassButtonStyleModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.buttonStyle(.glassProminent)
        } else {
            content.buttonStyle(.borderedProminent)
        }
    }
}
