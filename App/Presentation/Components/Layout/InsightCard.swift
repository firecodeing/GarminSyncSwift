import SwiftUI

/// "What this means" card: a 3 pt left accent bar over a 9 % accent wash
/// on the card background, with a bold lead-in followed by 13 pt body
/// text — the plain-language explanation card of the detail pages.
struct InsightCard: View {
    let accent: Color
    let leadIn: String
    let message: String

    /// The accent wash opacity over the card background.
    static let washOpacity = 0.09

    /// The left accent bar width.
    static let barWidth: CGFloat = 3

    /// The card corner radius (tighter than a data card, per the
    /// mockup).
    static let cornerRadius: CGFloat = 14

    var body: some View {
        (Text(leadIn)
            .fontWeight(.bold)
            + Text(" ") + Text(message))
            .font(VitalType.takeaway)
            .foregroundStyle(VitalPalette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(VitalPalette.card)
            .background(accent.opacity(Self.washOpacity), in: RoundedRectangle(cornerRadius: Self.cornerRadius))
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: Self.barWidth / 2)
                    .fill(accent)
                    .frame(width: Self.barWidth)
                    .padding(.vertical, 12)
            }
            .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius))
    }
}
