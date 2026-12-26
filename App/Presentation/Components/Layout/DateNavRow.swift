import SwiftUI

/// The shared day-navigation row of the detail screens, restyled to the
/// HTML `.date-nav` design: previous/next buttons with a 34 × 32 pt
/// visual size (card background, hairline border, 10 pt radius,
/// `ready`-tinted chevron, disabled at 35% opacity at the window edges)
/// whose hit areas expand to at least 44 pt so the accessibility
/// touch-target floor holds, and the selected date label centered in
/// the 15 pt bold `navDate` type. The row never lets the selection run
/// past either edge.
struct DateNavRow: View {
    let date: Date
    var canGoPrevious: Bool
    var canGoNext: Bool
    var onPrevious: () -> Void
    var onNext: () -> Void

    /// The visual button size per the HTML `.date-nav button`.
    static let buttonWidth: CGFloat = 34
    static let buttonHeight: CGFloat = 32
    /// The expanded hit area (the accessibility touch-target floor).
    static let hitArea: CGFloat = 44

    var body: some View {
        HStack {
            chevron(
                systemName: "chevron.left",
                label: String(localized: "Previous day"),
                enabled: canGoPrevious,
                action: onPrevious
            )
            Spacer()
            Text(DateFormatters.dayTitle(date))
                .font(VitalType.navDate)
                .foregroundStyle(VitalPalette.ink)
                .lineLimit(1)
            Spacer()
            chevron(
                systemName: "chevron.right",
                label: String(localized: "Next day"),
                enabled: canGoNext,
                action: onNext
            )
        }
    }

    /// One chevron button: a 34 × 32 pt bordered visual inside a 44 pt
    /// hit area, quiet (35% opacity) when disabled at a window edge.
    private func chevron(
        systemName: String,
        label: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            guard enabled else { return }
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(VitalPalette.ready)
                .frame(width: Self.buttonWidth, height: Self.buttonHeight)
                .background(VitalPalette.card, in: RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(VitalPalette.hairline)
                )
                .vitalCardShadow()
                .opacity(enabled ? 1 : 0.35)
        }
        .frame(width: Self.hitArea, height: Self.hitArea)
        .contentShape(Rectangle())
        .accessibilityLabel(label)
        .disabled(!enabled)
    }
}
