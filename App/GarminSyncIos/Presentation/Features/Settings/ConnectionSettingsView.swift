import SwiftUI

@MainActor
struct ConnectionSettingsView: View {
    @AppStorage("autoConnect") private var autoConnect = true
    @AppStorage("syncOnConnect") private var syncOnConnect = true

    var body: some View {
        Form {
            Section("Connection") {
                Toggle("Connect automatically", isOn: $autoConnect)
                Toggle("Sync when connected", isOn: $syncOnConnect)
            }
        }
        .navigationTitle("Connection")
    }
}
