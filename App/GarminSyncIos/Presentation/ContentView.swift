import SwiftUI

@MainActor
struct ContentView: View {
    @ObservedObject var scanViewModel: ScanViewModel
    @ObservedObject var dashboardViewModel: DashboardViewModel
    @ObservedObject var liveViewModel: LiveViewModel

    @State private var selectedTab: AppTab = .dashboard

    var body: some View {
        NavigationStack {
            TabView(selection: $selectedTab) {
                DashboardView(
                    viewModel: dashboardViewModel,
                    liveViewModel: liveViewModel,
                    selectedTab: $selectedTab
                )
                .tabItem {
                    Label("Dashboard", systemImage: "square.grid.2x2")
                }
                .tag(AppTab.dashboard)
                ScanView(viewModel: scanViewModel)
                    .tabItem {
                        Label("Scan", systemImage: "antenna.radiowaves.left.and.right")
                    }
                    .tag(AppTab.scan)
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
