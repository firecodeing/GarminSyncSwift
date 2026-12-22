import SwiftUI

/// Warning banner shown on the dashboard while the watch is not connected.
/// The dashboard parameterizes the variant (Bluetooth off vs. watch not
/// connected) through the system image, title and message; the action
/// shortcuts to the Settings tab.
struct ConnectionWarningBanner: View {
    let systemImage: String
    let title: String
    let message: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        CardSurface {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.title2)
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button(actionTitle, action: action)
                    .prominentGlassButtonStyle()
            }
        }
    }
}
