import SwiftUI

/// Fixed Garmin-blue gradient wash for Field Instrument page subtitles and
/// headers: a quiet blue fade from the top of the page, masked to disappear
/// at the bottom so it blends into the page background. The wash uses
/// `FieldPalette.garminBlue` at ~10% opacity on the light surface and ~14%
/// on the dark surface, where the token resolves to a brighter blue. There
/// is no accent parameter — the brand blue is fixed. Callers apply
/// `.ignoresSafeArea()` to extend the wash under the status bar and
/// navigation bar.
struct SubtitleGradient: View {
    let height: CGFloat

    init(height: CGFloat = 240) {
        self.height = height
    }

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        LinearGradient(
            colors: [
                FieldPalette.garminBlue.opacity(topOpacity),
                FieldPalette.garminBlue.opacity(midOpacity),
                .clear,
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: height)
        .mask {
            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: .white, location: 0),
                    .init(color: .white, location: 0.6),
                    .init(color: .clear, location: 1),
                ]),
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    /// The dark token is a brighter blue, so the wash runs slightly stronger
    /// there to stay visible against the dark surface.
    private var topOpacity: Double {
        colorScheme == .dark ? 0.14 : 0.1
    }

    private var midOpacity: Double {
        colorScheme == .dark ? 0.06 : 0.04
    }
}
