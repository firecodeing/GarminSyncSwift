import SwiftUI

/// Shared card surface for grouped pages: standard padding, a rounded
/// appearance-adaptive background, and a subtle semantic stroke so cards
/// stay clearly visible against the page background in both appearances.
/// On iOS 26+ the card is a translucent Liquid Glass surface floating on
/// the page backdrop; on earlier versions the current opaque card and
/// stroke are kept exactly as before.
///
/// Deprecated for Field Instrument screens — use bare content on
/// `FieldPageBackground` instead. Still used by MetricCardView (LiveScreen)
/// and ConnectionWarningBanner pending their redesign.
struct CardSurface<Content: View>: View {
    private let cornerRadius: CGFloat
    private let content: Content

    init(cornerRadius: CGFloat = 12, @ViewBuilder content: () -> Content) {
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    var body: some View {
        content
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(CardSurfaceModifier(cornerRadius: cornerRadius))
    }
}

private struct CardSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(in: RoundedRectangle(cornerRadius: cornerRadius))
        } else {
            content
                .background(cardBackground, in: RoundedRectangle(cornerRadius: cornerRadius))
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                }
        }
    }

    private var cardBackground: Color {
        if colorScheme == .dark {
            return Color(.secondarySystemBackground)
        }
        return Color(.systemBackground)
    }
}
