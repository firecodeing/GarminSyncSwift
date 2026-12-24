import SwiftUI

extension View {
    /// Field Instrument page background: the `FieldPalette.surface` color
    /// behind the content with the system scroll content background hidden.
    /// Replaces the `Color(.systemGroupedBackground)` +
    /// `.scrollContentBackground(.hidden)` pattern on Field screens.
    func fieldPageBackground() -> some View {
        modifier(FieldPageBackground())
    }
}

/// Bundles the Field Instrument page background: `FieldPalette.surface`
/// behind the content and a hidden system scroll content background, so
/// scroll views sit on the design-token surface instead of the grouped
/// system background.
struct FieldPageBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(FieldPalette.surface)
            .scrollContentBackground(.hidden)
    }
}
