import Foundation
import SwiftUI

@MainActor
struct SettingsView: View {
    @ObservedObject var dashboardViewModel: DashboardViewModel
    @ObservedObject var scanViewModel: ScanViewModel

    var body: some View {
        Form {
            Section {
                NavigationLink("Device") {
                    DeviceSettingsView(
                        dashboardViewModel: dashboardViewModel,
                        scanViewModel: scanViewModel
                    )
                }
                NavigationLink("Sync") {
                    SyncSettingsView(
                        dashboardViewModel: dashboardViewModel
                    )
                }
                NavigationLink("Connection") {
                    ConnectionSettingsView()
                }
                NavigationLink("About") {
                    AboutSettingsView()
                }
            }
        }
        .navigationTitle("Settings")
    }
}
