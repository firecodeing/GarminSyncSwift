import SwiftUI

@MainActor
struct ContentView: View {
    @ObservedObject var scanViewModel: ScanViewModel
    @ObservedObject var dashboardViewModel: DeviceViewModel
    @ObservedObject var liveViewModel: LiveViewModel
    @ObservedObject var registrationViewModel: DeviceRegistrationViewModel

    @AppStorage("accentColorPreference") private var accentColorPreference: String =
        AppAccentColor.systemBlue.rawValue
    @State private var selectedTab: AppTab = .summary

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
    }

    var body: some View {
        Group {
            if registrationViewModel.isDeviceRegistered {
                TabView(selection: $selectedTab) {
                    NavigationStack {
                        DashboardView(
                            viewModel: dashboardViewModel,
                            liveViewModel: liveViewModel,
                            accentColor: accentColor,
                            selectedTab: $selectedTab
                        )
                    }
                    .tabItem {
                        Label("Summary", systemImage: "heart.text.square.fill")
                    }
                    .tag(AppTab.summary)
                    NavigationStack {
                        SettingsView(
                            dashboardViewModel: dashboardViewModel,
                            scanViewModel: scanViewModel,
                            registrationViewModel: registrationViewModel,
                            accentColor: accentColorBinding
                        )
                    }
                    .tabItem {
                        Label("Settings", systemImage: "gearshape.fill")
                    }
                    .tag(AppTab.settings)
                }
                .tint(accentColor)
                .alert("Connection Error", isPresented: errorBinding) {
                    Button("OK") { dashboardViewModel.dismissError() }
                } message: {
                    Text(dashboardViewModel.errorMessage ?? "")
                }
            } else {
                NavigationStack {
                    ScanView(viewModel: scanViewModel)
                }
                .tint(accentColor)
                .alert("Connection Error", isPresented: errorBinding) {
                    Button("OK") { dashboardViewModel.dismissError() }
                } message: {
                    Text(dashboardViewModel.errorMessage ?? "")
                }
            }
        }
    }

    private var accentColor: Color {
        AppAccentColor(rawValue: accentColorPreference)?.color ?? AppAccentColor.systemBlue.color
    }

    private var accentColorBinding: Binding<AppAccentColor> {
        Binding(
            get: { AppAccentColor(rawValue: accentColorPreference) ?? .systemBlue },
            set: { accentColorPreference = $0.rawValue }
        )
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { dashboardViewModel.errorMessage != nil },
            set: { if !$0 { dashboardViewModel.dismissError() } }
        )
    }
}
