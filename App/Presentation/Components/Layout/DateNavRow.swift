import SwiftUI

/// The shared day-navigation row of the detail screens: previous/next
/// chevron buttons (44 pt targets, localized "Previous day"/"Next day"
/// accessibility labels, tinted the bright-teal readiness accent) with
/// the selected date label centered in the screen-title type. The
/// chevrons disable at the navigation window edges (next at today,
/// previous at the window start), and the row never lets the selection
/// run past either edge.
struct DateNavRow: View {
    let date: Date
    var canGoPrevious: Bool
    var canGoNext: Bool
    var onPrevious: () -> Void
    var onNext: () -> Void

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
                .font(VitalType.screenTitle)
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

    /// One 44 pt chevron button, quiet when disabled at a window edge.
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
                .font(VitalType.metric)
                .foregroundStyle(enabled ? VitalPalette.ready : VitalPalette.ink3)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .disabled(!enabled)
    }
}
