import Foundation
import GarminCore
import SwiftUI

@MainActor
@main
struct GarminSyncIosApp: App {
    private let scanScreenViewModel: ScanScreenViewModel
    private let dashboardScreenViewModel: DashboardScreenViewModel
    private let syncSettingsScreenViewModel: SyncSettingsScreenViewModel
    private let deviceSettingsScreenViewModel: DeviceSettingsScreenViewModel
    #if DEBUG
    private let debugSettingsScreenViewModel: DebugSettingsScreenViewModel
    private var persistenceService: SyncPersistenceService?
    #endif
    private let activityDetailScreenViewModel: ActivityDetailScreenViewModel
    private let sleepDetailScreenViewModel: SleepDetailScreenViewModel
    private let stressDetailScreenViewModel: StressDetailScreenViewModel
    private let bodyBatteryDetailScreenViewModel: BodyBatteryDetailScreenViewModel
    private let heartRateDetailScreenViewModel: HeartRateDetailScreenViewModel
    private let hrvDetailScreenViewModel: HrvDetailScreenViewModel
    private let liveScreenViewModel: LiveScreenViewModel
    private let insightsScreenViewModel: InsightsScreenViewModel
    private let registrationViewModel: DeviceRegistrationViewModel
    /// nil on platforms without SwiftData; the Settings row then shows a
    /// "not available" state.
    private let fitImportViewModel: FitImportViewModel?
    private let backgroundSyncManager: BackgroundSyncManager
    private let alertPresenter: TransientAlertRepository

    init() {
        #if DEBUG
        DebugLogRecorder.shared.isEnabled = UserDefaults.standard.bool(
            forKey: DebugLogRecorder.enabledDefaultsKey
        )
        #endif
        let bleRepository = BLEGarminRepository()
        let registrationStore = DeviceRegistrationStore()
        let fileSyncService = GarminFileSyncService(bleRepository: bleRepository)
        // The device-information identity is read on the Main actor (UIDevice
        // is Main-actor-isolated) and cached behind a mutex for the
        // queue-confined packet path.
        fileSyncService.deviceInformationIdentity = GarminFileSyncService.currentDeviceIdentity()
        let liveMetricsService = LiveMetricsService(bleRepository: bleRepository)

        // Export directory and transient alerts (A5, FLAG-9).
        fileSyncService.fileExportRepository = FileExportDirectoryStore()
        let alertPresenter = TransientAlertPresenter()
        self.alertPresenter = alertPresenter
        // Forward the sync service's FLAG-9 transient alerts into the
        // UI-facing presenter. The forward needs no Main-actor access (the
        // presenter multicasts thread-safely), so the long-lived
        // subscription runs `@concurrent`.
        Task { @concurrent [fileSyncService, alertPresenter] in
            for await alert in fileSyncService.transientAlerts {
                alertPresenter.present(alert)
            }
        }

        let healthStatsRepository: any HealthStatsRepository
        let myDayStatsRepository: any MyDayStatsRepository
        var fitImportService: FitFileImportService?
        #if canImport(SwiftData)
        let healthKitService = HealthKitExportService()
        let service = SyncPersistenceService(healthKitRepository: healthKitService)
        fitImportService = FitFileImportService(
            persistence: service,
            registrationStore: registrationStore,
            deviceRepository: bleRepository,
            healthKitRepository: healthKitService
        )
        #if DEBUG
        persistenceService = service
        #endif
        fileSyncService.syncPersistenceService = service
        fileSyncService.healthKitRepository = healthKitService
        healthStatsRepository = service
        myDayStatsRepository = service
        #else
        #if DEBUG
        persistenceService = nil
        #endif
        fitImportService = nil
        healthStatsRepository = NullHealthStatsRepository()
        myDayStatsRepository = NullMyDayStatsRepository()
        #endif

        let startScanningUseCase = StartScanningUseCase(repository: bleRepository)
        let stopScanningUseCase = StopScanningUseCase(repository: bleRepository)
        let connectUseCase = ConnectGarminDeviceUseCase(repository: bleRepository)
        let disconnectUseCase = DisconnectGarminDeviceUseCase(repository: bleRepository)
        let reconnectLastDeviceUseCase = ReconnectLastDeviceUseCase(repository: bleRepository)

        let scanStateUseCase = ScanStateUseCase(repository: bleRepository)
        let dashboardStateUseCase = DashboardStateUseCase(
            deviceRepository: bleRepository,
            fileSyncRepository: fileSyncService,
            registrationRepository: registrationStore
        )
        let syncPipeline = SyncPipelineUseCase(fileSyncRepository: fileSyncService)
        let resetSyncedFlagsUseCase = ResetSyncedFlagsUseCase(repository: fileSyncService)
        let dashboardHealthStats = DashboardHealthStats(repository: healthStatsRepository)
        let myDayStats = MyDayStats(repository: myDayStatsRepository)
        let healthInsights = HealthInsights(repository: healthStatsRepository)
        let graphSeries = GraphSeries(
            healthStatsRepository: healthStatsRepository,
            myDayStatsRepository: myDayStatsRepository
        )
        liveScreenViewModel = LiveScreenViewModel(repository: liveMetricsService)

        let deviceRegistrationUseCase = DeviceRegistrationUseCase(store: registrationStore)
        let forgetDeviceUseCase = ForgetDeviceUseCase(store: registrationStore)
        registrationViewModel = DeviceRegistrationViewModel(
            useCase: deviceRegistrationUseCase,
            forgetDeviceUseCase: forgetDeviceUseCase
        )

        scanScreenViewModel = ScanScreenViewModel(
            stateUseCase: scanStateUseCase,
            startScanningUseCase: startScanningUseCase,
            stopScanningUseCase: stopScanningUseCase,
            connectUseCase: connectUseCase,
            reconnectLastDeviceUseCase: reconnectLastDeviceUseCase
        )
        let dashboardViewModel = DashboardScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            syncPipeline: syncPipeline,
            healthStatsUseCase: dashboardHealthStats,
            myDayStatsUseCase: myDayStats,
            insightsUseCase: healthInsights
        )
        dashboardScreenViewModel = dashboardViewModel
        syncSettingsScreenViewModel = SyncSettingsScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            syncPipeline: syncPipeline,
            resetSyncedFlagsUseCase: resetSyncedFlagsUseCase
        )
        deviceSettingsScreenViewModel = DeviceSettingsScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            disconnectUseCase: disconnectUseCase,
            forgetDeviceUseCase: forgetDeviceUseCase
        )
        fitImportViewModel = fitImportService.map {
            FitImportViewModel(service: $0, reloadStats: { dashboardViewModel.loadHealthStats() })
        }
        #if DEBUG
        debugSettingsScreenViewModel = DebugSettingsScreenViewModel(
            persistenceService: persistenceService,
            reloadStats: { dashboardViewModel.loadHealthStats() }
        )
        #endif
        activityDetailScreenViewModel = ActivityDetailScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            healthStatsUseCase: dashboardHealthStats,
            graphSeriesUseCase: graphSeries
        )
        sleepDetailScreenViewModel = SleepDetailScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            graphSeriesUseCase: graphSeries
        )
        stressDetailScreenViewModel = StressDetailScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            myDayStatsUseCase: myDayStats,
            graphSeriesUseCase: graphSeries
        )
        bodyBatteryDetailScreenViewModel = BodyBatteryDetailScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            myDayStatsUseCase: myDayStats,
            graphSeriesUseCase: graphSeries
        )
        heartRateDetailScreenViewModel = HeartRateDetailScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            healthStatsUseCase: dashboardHealthStats,
            graphSeriesUseCase: graphSeries
        )
        hrvDetailScreenViewModel = HrvDetailScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            myDayStatsUseCase: myDayStats,
            graphSeriesUseCase: graphSeries
        )
        insightsScreenViewModel = InsightsScreenViewModel(
            useCase: healthInsights,
            stateUseCase: dashboardStateUseCase
        )
        backgroundSyncManager = BackgroundSyncManager(
            repository: bleRepository,
            store: registrationStore
        )
        backgroundSyncManager.scheduleBackgroundSync()
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            ContentView(
                scanScreenViewModel: scanScreenViewModel,
                dashboardScreenViewModel: dashboardScreenViewModel,
                syncSettingsScreenViewModel: syncSettingsScreenViewModel,
                deviceSettingsScreenViewModel: deviceSettingsScreenViewModel,
                fitImportViewModel: fitImportViewModel,
                debugSettingsScreenViewModel: debugSettingsScreenViewModel,
                activityDetailScreenViewModel: activityDetailScreenViewModel,
                sleepDetailScreenViewModel: sleepDetailScreenViewModel,
                stressDetailScreenViewModel: stressDetailScreenViewModel,
                bodyBatteryDetailScreenViewModel: bodyBatteryDetailScreenViewModel,
                heartRateDetailScreenViewModel: heartRateDetailScreenViewModel,
                hrvDetailScreenViewModel: hrvDetailScreenViewModel,
                liveScreenViewModel: liveScreenViewModel,
                insightsScreenViewModel: insightsScreenViewModel,
                registrationViewModel: registrationViewModel,
                alertPresenter: alertPresenter
            )
            #else
            ContentView(
                scanScreenViewModel: scanScreenViewModel,
                dashboardScreenViewModel: dashboardScreenViewModel,
                syncSettingsScreenViewModel: syncSettingsScreenViewModel,
                deviceSettingsScreenViewModel: deviceSettingsScreenViewModel,
                fitImportViewModel: fitImportViewModel,
                activityDetailScreenViewModel: activityDetailScreenViewModel,
                sleepDetailScreenViewModel: sleepDetailScreenViewModel,
                stressDetailScreenViewModel: stressDetailScreenViewModel,
                bodyBatteryDetailScreenViewModel: bodyBatteryDetailScreenViewModel,
                heartRateDetailScreenViewModel: heartRateDetailScreenViewModel,
                hrvDetailScreenViewModel: hrvDetailScreenViewModel,
                liveScreenViewModel: liveScreenViewModel,
                insightsScreenViewModel: insightsScreenViewModel,
                registrationViewModel: registrationViewModel,
                alertPresenter: alertPresenter
            )
            #endif
        }
    }
}

/// Null repository used when SwiftData is unavailable, so the My Day
/// dashboard shows its placeholders instead of fabricated data. Mirrors
/// the NullHealthStatsRepository fallback pattern. Not Main-actor-isolated:
/// the protocol is de-isolated and the struct is Sendable by inference.
private struct NullMyDayStatsRepository: MyDayStatsRepository {
    func lastSyncDate(deviceId: String) async -> Date? {
        nil
    }

    func latestSleepSession(deviceId: String) async -> MyDayStatsSnapshot.SleepSession? {
        nil
    }

    func latestSleepAssessment(deviceId: String) async -> MyDayStatsSnapshot.SleepAssessment? {
        nil
    }

    func sleepStageEvents(
        deviceId: String,
        session: MyDayStatsSnapshot.SleepSession
    ) async -> [MyDayStatsSnapshot.SleepStageEvent] {
        []
    }

    func recentSleepSessions(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.SleepSession] {
        []
    }

    func bodyBatterySamples(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.BodyBatteryPoint] {
        []
    }

    func stressSamples(deviceId: String, from: Date, to: Date) async -> [MyDayStatsSnapshot.StressPoint] {
        []
    }

    func activityMarkers(deviceId: String, from: Date, to: Date) async -> [MyDayStatsSnapshot.ActivityMarker] {
        []
    }

    func latestHrvSummary(deviceId: String) async -> MyDayStatsSnapshot.HrvSummary? {
        nil
    }

    func hrvSamples(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.HrvPoint] {
        []
    }
}
