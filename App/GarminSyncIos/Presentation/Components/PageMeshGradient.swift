import SwiftUI

/// Soft accent-colored gradient hosted at the top of a tab page, behind the
/// page content and above the grouped page background. The palette is derived
/// from the app accent color blended with fixed companion hues, so it reacts
/// when the accent color changes in Settings -> Appearance. A fade mask makes
/// the bottom of the gradient transparent so it blends into the background
/// with no hard edge. The view extends only behind the top safe area, so it
/// reaches under the status bar without pushing into the tab bar. Falls back
/// to a linear gradient on iOS 17, where MeshGradient is unavailable.
struct PageMeshGradient: View {
    let accent: Color
    let height: CGFloat

    init(accent: Color, height: CGFloat = 300) {
        self.accent = accent
        self.height = height
    }

    var body: some View {
        Group {
            if #available(iOS 18.0, *) {
                meshGradient
            } else {
                linearGradient
            }
        }
        .mask {
            LinearGradient(
                colors: [.white, .white, .clear],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    @available(iOS 18.0, *)
    private var meshGradient: some View {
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
        .ignoresSafeArea(.all, edges: .top)
    }

    private var linearGradient: some View {
        LinearGradient(
            colors: palette,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .frame(height: height)
        .ignoresSafeArea(.all, edges: .top)
    }

    /// Palette derived from the accent color with soft companion hues;
    /// the bottom row fades toward the page background.
    private var palette: [Color] {
        [
            accent.opacity(0.85), soft(.purple), soft(.pink),
            soft(.orange), accent.opacity(0.45), soft(.blue),
            faint(.yellow), faint(.pink), faint(.purple),
        ]
    }

    private func soft(_ color: Color) -> Color {
        color.opacity(0.4)
    }

    private func faint(_ color: Color) -> Color {
        color.opacity(0.22)
    }
}
