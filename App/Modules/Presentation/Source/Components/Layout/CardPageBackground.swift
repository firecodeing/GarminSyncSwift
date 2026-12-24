import SwiftUI

extension View {
    /// The Vital page background: the `VitalPalette.porcelain` base with
    /// the screen-area `VitalMeshGradient` layered on top of it (user
    /// amendment Q7) and the system scroll content background hidden.
    /// Content cards provide their own opaque `card` surfaces. Pass
    /// `nil` (the default) to skip the mesh and mount only the porcelain
    /// base.
    func cardPageBackground(_ area: VitalMeshArea? = nil) -> some View {
        modifier(CardPageBackground(area: area))
    }
}

/// Bundles the Vital page background layers, back to front: porcelain
/// base, then the atmospheric mesh wash on top of it — always beneath
/// the content, which is applied over the modifier.
struct CardPageBackground: ViewModifier {
    let area: VitalMeshArea?

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    VitalPalette.porcelain
                    if let area {
                        VitalMeshGradient(area: area)
                    }
                }
                .ignoresSafeArea()
            }
            .scrollContentBackground(.hidden)
    }
}
