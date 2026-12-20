import SwiftUI

@MainActor
struct ContentView: View {
    @ObservedObject var scanViewModel: ScanViewModel
    @ObservedObject var dashboardViewModel: DashboardViewModel
    @ObservedObject var liveViewModel: LiveViewModel

    var body: some View {
        NavigationStack {
            Group {
                if dashboardViewModel.connectedDevice != nil {
                    DashboardView(viewModel: dashboardViewModel, liveViewModel: liveViewModel)
                } else {
                    ScanView(viewModel: scanViewModel)
                }
            }
            .navigationTitle("GarminSync")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink("Settings") {
                        SettingsView()
                    }
                }
            }
        }
    }
}
