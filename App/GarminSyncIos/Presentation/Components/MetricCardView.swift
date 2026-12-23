import SwiftUI

/// Apple Health-style metric card: a tinted SF Symbol badge on a colored
/// rounded square, a caption title, and a large value with an optional
/// subtitle, on a rounded system background card.
///
/// Deprecated for Field Instrument screens — use `MetricRow` instead.
/// Still used by LiveScreen pending its redesign.
public struct MetricCardView: View {
    let title: String
    let value: String
    let systemImage: String
    let tint: Color
    let subtitle: String?

    public init(
        title: String,
        value: String,
        systemImage: String,
        tint: Color,
        subtitle: String? = nil
    ) {
        self.title = title
        self.value = value
        self.systemImage = systemImage
        self.tint = tint
        self.subtitle = subtitle
    }

    public var body: some View {
        CardSurface {
            HStack(spacing: 12) {
                badge
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(value)
                        .font(.title2.bold())
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(value)")
    }

    private var badge: some View {
        Image(systemName: systemImage)
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(width: 40, height: 40)
            .background(tint, in: RoundedRectangle(cornerRadius: 10))
    }
}
