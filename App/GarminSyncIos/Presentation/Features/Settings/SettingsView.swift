import Foundation
import SwiftUI

@MainActor
struct SettingsView: View {
    @ObservedObject var dashboardViewModel: DeviceViewModel
    @ObservedObject var scanViewModel: ScanViewModel
    @ObservedObject var registrationViewModel: DeviceRegistrationViewModel

    var body: some View {
        Form {
            Section {
                NavigationLink("Device") {
                    DeviceSettingsView(
                        dashboardViewModel: dashboardViewModel,
                        scanViewModel: scanViewModel,
                        registrationViewModel: registrationViewModel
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
