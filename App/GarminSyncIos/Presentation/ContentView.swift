import SwiftUI

@MainActor
struct ContentView: View {
    @ObservedObject var dashboardScreenViewModel: DashboardScreenViewModel
    let scanScreenViewModel: ScanScreenViewModel
    let syncSettingsScreenViewModel: SyncSettingsScreenViewModel
    let deviceSettingsScreenViewModel: DeviceSettingsScreenViewModel
    /// nil on platforms without SwiftData (the Settings row then shows a
    /// "not available" state).
    let fitImportViewModel: FitImportViewModel?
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

    @State private var selectedTab: AppTab = .summary
    @State private var transientAlert: TransientAlert?

    #if DEBUG
    init(
        scanScreenViewModel: ScanScreenViewModel,
        dashboardScreenViewModel: DashboardScreenViewModel,
        syncSettingsScreenViewModel: SyncSettingsScreenViewModel,
        deviceSettingsScreenViewModel: DeviceSettingsScreenViewModel,
        fitImportViewModel: FitImportViewModel?,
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
        self.fitImportViewModel = fitImportViewModel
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
        fitImportViewModel: FitImportViewModel?,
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
        self.fitImportViewModel = fitImportViewModel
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
                            selectedTab: $selectedTab
                        )
                    }
                    .tabItem {
                        Label(String(localized: "Summary"), systemImage: "heart.text.square.fill")
                    }
                    .tag(AppTab.summary)
                    NavigationStack {
                        // Insights is not part of Phase 1: its accent parameter
                        // stays, now fixed to the brand blue.
                        InsightsScreen(
                            viewModel: insightsScreenViewModel,
                            accentColor: FieldPalette.garminBlue
                        )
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
                            fitImportViewModel: fitImportViewModel,
                            debugSettingsViewModel: debugSettingsScreenViewModel
                        )
                        #else
                        SettingsScreen(
                            deviceSettingsViewModel: deviceSettingsScreenViewModel,
                            syncSettingsViewModel: syncSettingsScreenViewModel,
                            scanViewModel: scanScreenViewModel,
                            fitImportViewModel: fitImportViewModel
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
        .tint(FieldPalette.garminBlue)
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
