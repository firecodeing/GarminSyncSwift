import SwiftUI

@MainActor
struct ContentView: View {
    @ObservedObject var dashboardScreenViewModel: DashboardScreenViewModel
    let scanScreenViewModel: ScanScreenViewModel
    let syncSettingsScreenViewModel: SyncSettingsScreenViewModel
    let deviceSettingsScreenViewModel: DeviceSettingsScreenViewModel
    #if DEBUG
    let debugSettingsScreenViewModel: DebugSettingsScreenViewModel
    #endif
    let activityDetailScreenViewModel: ActivityDetailScreenViewModel
    let sleepDetailScreenViewModel: SleepDetailScreenViewModel
    let stressDetailScreenViewModel: StressDetailScreenViewModel
    let bodyBatteryDetailScreenViewModel: BodyBatteryDetailScreenViewModel
    let heartRateDetailScreenViewModel: HeartRateDetailScreenViewModel
    let hrvDetailScreenViewModel: HrvDetailScreenViewModel
    let liveScreenViewModel: LiveScreenViewModel
    let insightsScreenViewModel: InsightsScreenViewModel
    @ObservedObject var registrationViewModel: DeviceRegistrationViewModel
    let alertPresenter: TransientAlertRepository

    @AppStorage("accentColorPreference") private var accentColorPreference: String =
        AppAccentColor.systemBlue.rawValue
    @State private var selectedTab: AppTab = .summary
    @State private var transientAlert: TransientAlert?

    #if DEBUG
    init(
        scanScreenViewModel: ScanScreenViewModel,
        dashboardScreenViewModel: DashboardScreenViewModel,
        syncSettingsScreenViewModel: SyncSettingsScreenViewModel,
        deviceSettingsScreenViewModel: DeviceSettingsScreenViewModel,
        debugSettingsScreenViewModel: DebugSettingsScreenViewModel,
        activityDetailScreenViewModel: ActivityDetailScreenViewModel,
        sleepDetailScreenViewModel: SleepDetailScreenViewModel,
        stressDetailScreenViewModel: StressDetailScreenViewModel,
        bodyBatteryDetailScreenViewModel: BodyBatteryDetailScreenViewModel,
        heartRateDetailScreenViewModel: HeartRateDetailScreenViewModel,
        hrvDetailScreenViewModel: HrvDetailScreenViewModel,
        liveScreenViewModel: LiveScreenViewModel,
        insightsScreenViewModel: InsightsScreenViewModel,
        registrationViewModel: DeviceRegistrationViewModel,
        alertPresenter: TransientAlertRepository
    ) {
        _dashboardScreenViewModel = ObservedObject(wrappedValue: dashboardScreenViewModel)
        self.scanScreenViewModel = scanScreenViewModel
        self.syncSettingsScreenViewModel = syncSettingsScreenViewModel
        self.deviceSettingsScreenViewModel = deviceSettingsScreenViewModel
        self.debugSettingsScreenViewModel = debugSettingsScreenViewModel
        self.activityDetailScreenViewModel = activityDetailScreenViewModel
        self.sleepDetailScreenViewModel = sleepDetailScreenViewModel
        self.stressDetailScreenViewModel = stressDetailScreenViewModel
        self.bodyBatteryDetailScreenViewModel = bodyBatteryDetailScreenViewModel
        self.heartRateDetailScreenViewModel = heartRateDetailScreenViewModel
        self.hrvDetailScreenViewModel = hrvDetailScreenViewModel
        self.liveScreenViewModel = liveScreenViewModel
        self.insightsScreenViewModel = insightsScreenViewModel
        _registrationViewModel = ObservedObject(wrappedValue: registrationViewModel)
        self.alertPresenter = alertPresenter
    }
    #else
    init(
        scanScreenViewModel: ScanScreenViewModel,
        dashboardScreenViewModel: DashboardScreenViewModel,
        syncSettingsScreenViewModel: SyncSettingsScreenViewModel,
        deviceSettingsScreenViewModel: DeviceSettingsScreenViewModel,
        activityDetailScreenViewModel: ActivityDetailScreenViewModel,
        sleepDetailScreenViewModel: SleepDetailScreenViewModel,
        stressDetailScreenViewModel: StressDetailScreenViewModel,
        bodyBatteryDetailScreenViewModel: BodyBatteryDetailScreenViewModel,
        heartRateDetailScreenViewModel: HeartRateDetailScreenViewModel,
        hrvDetailScreenViewModel: HrvDetailScreenViewModel,
        liveScreenViewModel: LiveScreenViewModel,
        insightsScreenViewModel: InsightsScreenViewModel,
        registrationViewModel: DeviceRegistrationViewModel,
        alertPresenter: TransientAlertRepository
    ) {
        _dashboardScreenViewModel = ObservedObject(wrappedValue: dashboardScreenViewModel)
        self.scanScreenViewModel = scanScreenViewModel
        self.syncSettingsScreenViewModel = syncSettingsScreenViewModel
        self.deviceSettingsScreenViewModel = deviceSettingsScreenViewModel
        self.activityDetailScreenViewModel = activityDetailScreenViewModel
        self.sleepDetailScreenViewModel = sleepDetailScreenViewModel
        self.stressDetailScreenViewModel = stressDetailScreenViewModel
        self.bodyBatteryDetailScreenViewModel = bodyBatteryDetailScreenViewModel
        self.heartRateDetailScreenViewModel = heartRateDetailScreenViewModel
        self.hrvDetailScreenViewModel = hrvDetailScreenViewModel
        self.liveScreenViewModel = liveScreenViewModel
        self.insightsScreenViewModel = insightsScreenViewModel
        _registrationViewModel = ObservedObject(wrappedValue: registrationViewModel)
        self.alertPresenter = alertPresenter
    }
    #endif

    var body: some View {
        ZStack {
            if registrationViewModel.isDeviceRegistered {
                TabView(selection: $selectedTab) {
                    NavigationStack {
                        DashboardScreen(
                            viewModel: dashboardScreenViewModel,
                            liveViewModel: liveScreenViewModel,
                            activityDetailViewModel: activityDetailScreenViewModel,
                            sleepDetailViewModel: sleepDetailScreenViewModel,
                            stressDetailViewModel: stressDetailScreenViewModel,
                            bodyBatteryDetailViewModel: bodyBatteryDetailScreenViewModel,
                            heartRateDetailViewModel: heartRateDetailScreenViewModel,
                            hrvDetailViewModel: hrvDetailScreenViewModel,
                            accentColor: accentColor,
                            selectedTab: $selectedTab
                        )
                    }
                    .tabItem {
                        Label(String(localized: "Summary"), systemImage: "heart.text.square.fill")
                    }
                    .tag(AppTab.summary)
                    NavigationStack {
                        InsightsScreen(viewModel: insightsScreenViewModel, accentColor: accentColor)
                    }
                    .tabItem {
                        Label(String(localized: "Insights"), systemImage: "sparkles")
                    }
                    .tag(AppTab.insights)
                    NavigationStack {
                        #if DEBUG
                        SettingsScreen(
                            deviceSettingsViewModel: deviceSettingsScreenViewModel,
                            syncSettingsViewModel: syncSettingsScreenViewModel,
                            scanViewModel: scanScreenViewModel,
                            accentColor: accentColorBinding,
                            debugSettingsViewModel: debugSettingsScreenViewModel
                        )
                        #else
                        SettingsScreen(
                            deviceSettingsViewModel: deviceSettingsScreenViewModel,
                            syncSettingsViewModel: syncSettingsScreenViewModel,
                            scanViewModel: scanScreenViewModel,
                            accentColor: accentColorBinding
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
                    ScanScreen(viewModel: scanScreenViewModel)
                }
            }
        }
        .tint(accentColor)
        .alert(String(localized: "Connection Error"), isPresented: errorBinding) {
            Button(String(localized: "OK")) { dashboardScreenViewModel.dismissError() }
        } message: {
            Text(dashboardScreenViewModel.errorMessage ?? "")
        }
        .task {
            for await alert in alertPresenter.alerts {
                transientAlert = alert
            }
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
            get: { dashboardScreenViewModel.errorMessage != nil },
            set: { if !$0 { dashboardScreenViewModel.dismissError() } }
        )
    }

    private var transientAlertBinding: Binding<Bool> {
        Binding(
            get: { transientAlert != nil },
            set: { if !$0 { transientAlert = nil } }
        )
    }
}
