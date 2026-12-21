import SwiftUI

/// Shared card surface for grouped pages: standard padding, a rounded
/// appearance-adaptive background, and a subtle semantic stroke so cards
/// stay clearly visible against the page background in both appearances.
struct CardSurface<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme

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
            .background(cardBackground, in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            }
    }

    private var cardBackground: Color {
        if colorScheme == .dark {
            return Color(.secondarySystemBackground)
        }
        return Color(.systemBackground)
    }
}
