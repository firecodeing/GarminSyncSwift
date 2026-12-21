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
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                NavigationStack {
                    if registrationViewModel.isDeviceRegistered {
                        TabView(selection: $selectedTab) {
                            DashboardView(
                                viewModel: dashboardViewModel,
                                liveViewModel: liveViewModel,
                                selectedTab: $selectedTab
                            )
                            .tabItem {
                                Label("Summary", systemImage: "heart.text.square.fill")
                            }
                            .tag(AppTab.summary)
                            SettingsView(
                                dashboardViewModel: dashboardViewModel,
                                scanViewModel: scanViewModel,
                                registrationViewModel: registrationViewModel,
                                accentColor: accentColorBinding
                            )
                            .tabItem {
                                Label("Settings", systemImage: "gearshape.fill")
                            }
                            .tag(AppTab.settings)
                        }
                    } else {
                        ScanView(viewModel: scanViewModel)
                    }
                }
                .tint(accentColor)
                .alert("Connection Error", isPresented: errorBinding) {
                    Button("OK") { dashboardViewModel.dismissError() }
                } message: {
                    Text(dashboardViewModel.errorMessage ?? "")
                }

                PageMeshGradient(accent: accentColor, height: proxy.safeAreaInsets.top)
                    .allowsHitTesting(false)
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
