import SwiftUI

@MainActor
struct ContentView: View {
    @ObservedObject var scanViewModel: ScanViewModel
    @ObservedObject var dashboardViewModel: DeviceViewModel
    @ObservedObject var liveViewModel: LiveViewModel
    @ObservedObject var registrationViewModel: DeviceRegistrationViewModel

    @State private var selectedTab: AppTab

    init(
        scanViewModel: ScanViewModel,
        dashboardViewModel: DeviceViewModel,
        liveViewModel: LiveViewModel,
        registrationViewModel: DeviceRegistrationViewModel
    ) {
        _scanViewModel = ObservedObject(wrappedValue: scanViewModel)
        _dashboardViewModel = ObservedObject(wrappedValue: dashboardViewModel)
        _liveViewModel = ObservedObject(wrappedValue: liveViewModel)
        _registrationViewModel = ObservedObject(wrappedValue: registrationViewModel)
        _selectedTab = State(
            initialValue: registrationViewModel.isDeviceRegistered ? .dashboard : .scan
        )
    }

    var body: some View {
        NavigationStack {
            TabView(selection: $selectedTab) {
                DashboardView(
                    viewModel: dashboardViewModel,
                    liveViewModel: liveViewModel,
                    isDeviceRegistered: registrationViewModel.isDeviceRegistered,
                    selectedTab: $selectedTab
                )
                .tabItem {
                    Label("Dashboard", systemImage: "square.grid.2x2")
                }
                .tag(AppTab.dashboard)
                if visibleTabs.contains(.scan) {
                    ScanView(viewModel: scanViewModel)
                        .tabItem {
                            Label("Scan", systemImage: "antenna.radiowaves.left.and.right")
                        }
                        .tag(AppTab.scan)
                }
                SettingsView(
                    dashboardViewModel: dashboardViewModel,
                    scanViewModel: scanViewModel,
                    registrationViewModel: registrationViewModel
                )
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
                .tag(AppTab.settings)
            }
            .navigationTitle("GarminSync")
            .onChange(of: registrationViewModel.isDeviceRegistered) { _, isRegistered in
                if isRegistered && selectedTab == .scan {
                    selectedTab = .dashboard
                }
            }
        }
        .alert("Connection Error", isPresented: errorBinding) {
            Button("OK") { dashboardViewModel.dismissError() }
        } message: {
            Text(dashboardViewModel.errorMessage ?? "")
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { dashboardViewModel.errorMessage != nil },
            set: { if !$0 { dashboardViewModel.dismissError() } }
        )
    }

    private var visibleTabs: [AppTab] {
        AppTab.visibleTabs(isDeviceRegistered: registrationViewModel.isDeviceRegistered)
    }
}
