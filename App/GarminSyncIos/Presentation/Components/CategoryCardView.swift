import SwiftUI

/// Garmin-style category card frame: a colored SF Symbol icon and the
/// category title at the top left, a chevron at the top right, and a
/// content slot below. The whole card is wrapped in a NavigationLink so
/// tapping it (including the chevron) pushes the card's detail page.
/// Timestamps live in the screen-header subtitle (D9), not on the card.
struct CategoryCardView<Content: View>: View {
    let icon: String
    let iconTint: Color
    let title: String
    let content: Content
    private let destination: AnyView

    init(
        destination: some View,
        icon: String,
        iconTint: Color,
        title: String,
        @ViewBuilder content: () -> Content
    ) {
        self.destination = AnyView(destination)
        self.icon = icon
        self.iconTint = iconTint
        self.title = title
        self.content = content()
    }

    var body: some View {
        NavigationLink {
            destination
        } label: {
            CardSurface(cornerRadius: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    content
                }
                .foregroundStyle(.primary)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(iconTint)
            Text(title)
                .font(.headline)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }
}
