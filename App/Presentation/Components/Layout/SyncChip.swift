import SwiftUI

/// The sync chip of the dashboard header: a capsule with the `good` dot
/// and the last sync time, e.g. "Synced 07:42". Renders nothing when
/// there is no sync date — no sync time is ever fabricated.
struct SyncChip: View {
    let lastSync: Date?

    init(lastSync: Date?) {
        self.lastSync = lastSync
    }

    var body: some View {
        if let lastSync {
            HStack(spacing: 6) {
                Circle()
                    .fill(VitalPalette.good)
                    .frame(width: 7, height: 7)
                Text(
                    String(
                        format: NSLocalizedString(
                            "Synced %@",
                            comment: "Sync chip: last sync time"
                        ),
                        syncTimeFormatter.string(from: lastSync)
                    )
                )
                .font(VitalType.caption)
                .monospacedDigit()
                .foregroundStyle(VitalPalette.ink2)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(VitalPalette.card)
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(VitalPalette.hairline))
            .vitalCardShadow()
        }
    }

    /// Fixed HH:mm format for the chip label.
    private var syncTimeFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }
}
