import SwiftUI

/// Soft mesh gradient hosted at the top of a tab page, behind the page
/// content. Uses the Field Instrument palette (garminBlue, green, indigo)
/// at low opacity so it frames the page without overwhelming the content.
/// A fade mask makes the bottom transparent so it blends into the surface
/// with no hard edge. Callers apply `.ignoresSafeArea()` to extend it under
/// the status bar and navigation bar.
struct FieldMeshGradient: View {
    let height: CGFloat

    init(height: CGFloat = 280) {
        self.height = height
    }

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        MeshGradient(
            width: 3,
            height: 3,
            points: [
                .init(0.0, 0.0), .init(0.5, 0.0), .init(1.0, 0.0),
                .init(0.0, 0.5), .init(0.5, 0.5), .init(1.0, 0.5),
                .init(0.0, 1.0), .init(0.5, 1.0), .init(1.0, 1.0),
            ],
            colors: palette
        )
        .frame(height: height)
        .mask {
            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: .white, location: 0.0),
                    .init(color: .white, location: 0.4),
                    .init(color: .white.opacity(0.4), location: 0.7),
                    .init(color: .clear, location: 1.0),
                ]),
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    /// Palette from Field Instrument tokens; bottom row transparent for fade.
    /// The light-mode opacities are higher than the dark-mode ones because
    /// the light surface is near-white, where the same alpha reads as almost
    /// invisible; dark mode keeps its original values.
    private var palette: [Color] {
        let base = colorScheme == .dark ? 0.18 : 0.22
        let soft = colorScheme == .dark ? 0.08 : 0.12
        return [
            FieldPalette.garminBlue.opacity(base),
            FieldPalette.indigo.opacity(soft),
            FieldPalette.green.opacity(soft),
            FieldPalette.indigo.opacity(soft),
            FieldPalette.garminBlue.opacity(base * 0.6),
            FieldPalette.teal.opacity(soft),
            .clear, .clear, .clear,
        ]
    }
}
