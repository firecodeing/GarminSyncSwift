import SwiftUI

@MainActor
struct ConnectionSettingsScreen: View {
    @AppStorage("autoConnect") private var autoConnect = true
    @AppStorage("syncOnConnect") private var syncOnConnect = true

    var body: some View {
        Form {
            Section("Connection") {
                Toggle(isOn: $autoConnect) {
                    toggledLabel(
                        title: "Connect automatically",
                        systemImage: "antenna.radiowaves.left.and.right"
                    )
                }
                Toggle(isOn: $syncOnConnect) {
                    toggledLabel(
                        title: "Sync when connected",
                        systemImage: "arrow.triangle.2.circlepath"
                    )
                }
            }
        }
        .navigationTitle("Connection")
    }

    private func toggledLabel(title: LocalizedStringKey, systemImage: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(Color.accentColor)
            Text(title)
        }
    }
}
