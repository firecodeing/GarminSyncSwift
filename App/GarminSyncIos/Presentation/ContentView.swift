import SwiftUI

@MainActor
struct ContentView: View {
    @ObservedObject var scanViewModel: ScanViewModel
    @ObservedObject var dashboardViewModel: DeviceViewModel
    @ObservedObject var liveViewModel: LiveViewModel
    @ObservedObject var insightsViewModel: InsightsViewModel
    @ObservedObject var registrationViewModel: DeviceRegistrationViewModel
    #if DEBUG
    let persistenceService: SyncPersistenceService?
    #endif
    let alertPresenter: TransientAlertRepository
    let legacySyncFlushSetting: LegacySyncFlushSettingUseCaseProtocol

    @AppStorage("accentColorPreference") private var accentColorPreference: String =
        AppAccentColor.systemBlue.rawValue
    @State private var selectedTab: AppTab = .summary
    @State private var transientAlert: TransientAlert?

    #if DEBUG
    init(
        scanViewModel: ScanViewModel,
        dashboardViewModel: DeviceViewModel,
        liveViewModel: LiveViewModel,
        insightsViewModel: InsightsViewModel,
        registrationViewModel: DeviceRegistrationViewModel,
        persistenceService: SyncPersistenceService?,
        alertPresenter: TransientAlertRepository,
        legacySyncFlushSetting: LegacySyncFlushSettingUseCaseProtocol
    ) {
        _scanViewModel = ObservedObject(wrappedValue: scanViewModel)
        _dashboardViewModel = ObservedObject(wrappedValue: dashboardViewModel)
        _liveViewModel = ObservedObject(wrappedValue: liveViewModel)
        _insightsViewModel = ObservedObject(wrappedValue: insightsViewModel)
        _registrationViewModel = ObservedObject(wrappedValue: registrationViewModel)
        self.persistenceService = persistenceService
        self.alertPresenter = alertPresenter
        self.legacySyncFlushSetting = legacySyncFlushSetting
    }
    #else
    init(
        scanViewModel: ScanViewModel,
        dashboardViewModel: DeviceViewModel,
        liveViewModel: LiveViewModel,
        insightsViewModel: InsightsViewModel,
        registrationViewModel: DeviceRegistrationViewModel,
        alertPresenter: TransientAlertRepository,
        legacySyncFlushSetting: LegacySyncFlushSettingUseCaseProtocol
    ) {
        _scanViewModel = ObservedObject(wrappedValue: scanViewModel)
        _dashboardViewModel = ObservedObject(wrappedValue: dashboardViewModel)
        _liveViewModel = ObservedObject(wrappedValue: liveViewModel)
        _insightsViewModel = ObservedObject(wrappedValue: insightsViewModel)
        _registrationViewModel = ObservedObject(wrappedValue: registrationViewModel)
        self.alertPresenter = alertPresenter
        self.legacySyncFlushSetting = legacySyncFlushSetting
    }
    #endif

    var body: some View {
        ZStack {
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
                        Label(String(localized: "Summary"), systemImage: "heart.text.square.fill")
                    }
                    .tag(AppTab.summary)
                    NavigationStack {
                        InsightsView(viewModel: insightsViewModel, accentColor: accentColor)
                    }
                    .tabItem {
                        Label(String(localized: "Insights"), systemImage: "sparkles")
                    }
                    .tag(AppTab.insights)
                    NavigationStack {
                        #if DEBUG
                        SettingsView(
                            dashboardViewModel: dashboardViewModel,
                            scanViewModel: scanViewModel,
                            registrationViewModel: registrationViewModel,
                            accentColor: accentColorBinding,
                            persistenceService: persistenceService,
                            legacySyncFlushSetting: legacySyncFlushSetting
                        )
                        #else
                        SettingsView(
                            dashboardViewModel: dashboardViewModel,
                            scanViewModel: scanViewModel,
                            registrationViewModel: registrationViewModel,
                            accentColor: accentColorBinding,
                            legacySyncFlushSetting: legacySyncFlushSetting
                        )
                        #endif
                    }
                    .tabItem {
                        Label(String(localized: "Settings"), systemImage: "gearshape.fill")
                    }
                    .tag(AppTab.settings)
                }
            } else {
                NavigationStack {
                    ScanView(viewModel: scanViewModel)
                }
            }
        }
        .tint(accentColor)
        .alert(String(localized: "Connection Error"), isPresented: errorBinding) {
            Button(String(localized: "OK")) { dashboardViewModel.dismissError() }
        } message: {
            Text(dashboardViewModel.errorMessage ?? "")
        }
        .onReceive(alertPresenter.alerts) { alert in
            transientAlert = alert
        }
        .alert(transientAlert?.title ?? "Sync", isPresented: transientAlertBinding) {
            Button("OK") { transientAlert = nil }
        } message: {
            Text(transientAlert?.message ?? "")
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

    private var transientAlertBinding: Binding<Bool> {
        Binding(
            get: { transientAlert != nil },
            set: { if !$0 { transientAlert = nil } }
        )
    }
}
