import Domain
import Foundation
import SwiftUI

@MainActor
public struct ContentView: View {
    @ObservedObject var dashboardScreenViewModel: DashboardScreenViewModel
    let scanScreenViewModel: ScanScreenViewModel
    let syncSettingsScreenViewModel: SyncSettingsScreenViewModel
    let deviceSettingsScreenViewModel: DeviceSettingsScreenViewModel
    let fitImportViewModel: FitImportViewModel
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
    let alertsUseCase: TransientAlertsUseCaseProtocol

    @State private var selectedTab: AppTab = .summary
    @State private var transientAlert: TransientAlert?
    #if DEBUG
    @State private var showsDebugSettings = false
    #endif

    #if DEBUG
    public init(
        scanScreenViewModel: ScanScreenViewModel,
        dashboardScreenViewModel: DashboardScreenViewModel,
        syncSettingsScreenViewModel: SyncSettingsScreenViewModel,
        deviceSettingsScreenViewModel: DeviceSettingsScreenViewModel,
        fitImportViewModel: FitImportViewModel,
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
        alertsUseCase: TransientAlertsUseCaseProtocol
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
        self.alertsUseCase = alertsUseCase
    }
    #else
    public init(
        scanScreenViewModel: ScanScreenViewModel,
        dashboardScreenViewModel: DashboardScreenViewModel,
        syncSettingsScreenViewModel: SyncSettingsScreenViewModel,
        deviceSettingsScreenViewModel: DeviceSettingsScreenViewModel,
        fitImportViewModel: FitImportViewModel,
        activityDetailScreenViewModel: ActivityDetailScreenViewModel,
        sleepDetailScreenViewModel: SleepDetailScreenViewModel,
        stressDetailScreenViewModel: StressDetailScreenViewModel,
        bodyBatteryDetailScreenViewModel: BodyBatteryDetailScreenViewModel,
        heartRateDetailScreenViewModel: HeartRateDetailScreenViewModel,
        hrvDetailScreenViewModel: HrvDetailScreenViewModel,
        liveScreenViewModel: LiveScreenViewModel,
        insightsScreenViewModel: InsightsScreenViewModel,
        registrationViewModel: DeviceRegistrationViewModel,
        alertsUseCase: TransientAlertsUseCaseProtocol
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
        self.alertsUseCase = alertsUseCase
    }
    #endif

    public var body: some View {
        ZStack {
            switch registrationViewModel.rootScreen {
            case .mainTabs:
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
                        InsightsScreen(viewModel: insightsScreenViewModel)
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
            case .setupScan:
                NavigationStack {
                    ScanScreen(viewModel: scanScreenViewModel)
                }
            }
            #if DEBUG
            ShakeDetector()
                .frame(width: 0, height: 0)
            #endif
        }
        .tint(FieldPalette.garminBlue)
        .alert(String(localized: "Connection Error"), isPresented: errorBinding) {
            Button(String(localized: "OK")) { dashboardScreenViewModel.dismissError() }
        } message: {
            Text(dashboardScreenViewModel.errorMessage ?? "")
        }
        .task {
            for await alert in alertsUseCase.execute().alerts {
                transientAlert = alert
            }
        }
        .alert(transientAlertTitle, isPresented: transientAlertBinding) {
            Button("OK") { transientAlert = nil }
        } message: {
            Text(transientAlertMessage)
        }
        #if DEBUG
        .onReceive(NotificationCenter.default.publisher(for: ShakeDetector.shakeNotification)) { _ in
            showsDebugSettings = true
        }
        .sheet(isPresented: $showsDebugSettings) {
            NavigationStack {
                DebugSettingsScreen(viewModel: debugSettingsScreenViewModel)
                    .toolbar {
                        Button("Done") {
                            showsDebugSettings = false
                        }
                    }
            }
        }
        #endif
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

    /// The alert dialog renders the Domain alert through the Presentation
    /// mapper, the only layer that localizes.
    private var transientAlertTitle: String {
        guard let alert = transientAlert else { return "Sync" }
        return TransientAlertPresentationMapper.title(for: alert)
    }

    private var transientAlertMessage: String {
        guard let alert = transientAlert else { return "" }
        return TransientAlertPresentationMapper.message(for: alert)
    }
}
