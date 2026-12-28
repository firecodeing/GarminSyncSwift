import Data
import Domain
import Foundation
import Presentation
import SwiftUI
import WidgetKit

@MainActor
@main
struct GarminSyncIosApp: App {
    private let scanScreenViewModel: ScanScreenViewModel
    private let dashboardScreenViewModel: DashboardScreenViewModel
    private let syncSettingsScreenViewModel: SyncSettingsScreenViewModel
    private let deviceSettingsScreenViewModel: DeviceSettingsScreenViewModel
    #if DEBUG
    private let debugSettingsScreenViewModel: DebugSettingsScreenViewModel
    private let persistenceService: SyncPersistenceService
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
    private let fitImportViewModel: FitImportViewModel
    private let backgroundSyncManager: BackgroundSyncManager
    private let alertPresenter: TransientAlertRepository
    private let alertsUseCase: TransientAlertsUseCaseProtocol

    init() {
        // The registration store is created first: the BLE repository
        // reads it to decide whether Bluetooth power-on may auto-connect
        // an OS-connected watch. A fresh install (no registered device)
        // must show the setup flow and wait for the user to explicitly
        // select and pair the watch; a returning registered user keeps
        // the automatic reconnect behavior.
        let registrationStore = DeviceRegistrationStore()
        // Seed the registration caches from the database row (Q7); the sync
        // accessors lazy-load on first access, this just warms them at
        // startup.
        Task { await registrationStore.load() }
        let bleRepository = BLEGarminRepository(shouldAutoConnect: { registrationStore.isDeviceRegistered })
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
        alertsUseCase = TransientAlertsUseCase(repository: alertPresenter)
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
        // Bumped after every saved write (BLE sync, FIT import, debug
        // seed): the snapshot caches of the dashboard/My Day/insights use
        // cases recompute only when this version moves.
        let dataVersion = DataVersionStore()
        // Reloads the home-screen widget after every saved write, on every
        // save path (A8, R3.4).
        let service = SyncPersistenceService(
            onDataSaved: {
                dataVersion.bump()
                WidgetCenter.shared.reloadAllTimelines()
            }
        )
        let fitImportService = FitFileImportService(
            persistence: service,
            registrationStore: registrationStore,
            deviceRepository: bleRepository
        )
        #if DEBUG
        persistenceService = service
        #endif
        fileSyncService.syncPersistenceService = service
        healthStatsRepository = service
        myDayStatsRepository = service

        let startScanningUseCase = StartScanningUseCase(repository: bleRepository)
        let stopScanningUseCase = StopScanningUseCase(repository: bleRepository)
        let startPairingUseCase = StartGarminPairingUseCase(repository: bleRepository)
        let confirmPairingUseCase = ConfirmGarminPairingUseCase(repository: bleRepository)
        let disconnectUseCase = DisconnectGarminDeviceUseCase(repository: bleRepository)
        let reconnectLastDeviceUseCase = ReconnectLastDeviceUseCase(repository: bleRepository)

        let scanStateUseCase = ScanStateUseCase(repository: bleRepository)
        let dashboardStateUseCase = DashboardStateUseCase(
            deviceRepository: bleRepository,
            fileSyncRepository: fileSyncService,
            registrationRepository: registrationStore
        )
        let syncPipeline = SyncPipelineUseCase(fileSyncRepository: fileSyncService)
        // Reloads the home-screen widget when a sync completes (A8, R3.4).
        // The subscription task keeps running for the app's lifetime.
        WidgetReloadObserver().observe(progress: syncPipeline.progress)
        let resetSyncedFlagsUseCase = ResetSyncedFlagsUseCase(repository: fileSyncService)
        let dashboardHealthStats = DashboardHealthStats(
            repository: healthStatsRepository,
            cache: SnapshotCache(version: dataVersion)
        )
        let myDayStats = MyDayStats(
            repository: myDayStatsRepository,
            cache: SnapshotCache(version: dataVersion)
        )
        // The shared source of the watch-reported HRV night average: both
        // the dashboard summary and the HRV detail screen read it.
        let hrvNightSummary = HrvNightSummary(repository: myDayStatsRepository)
        let healthInsights = HealthInsights(
            repository: healthStatsRepository,
            cache: SnapshotCache(version: dataVersion)
        )
        let graphSeries = GraphSeries(
            healthStatsRepository: healthStatsRepository,
            myDayStatsRepository: myDayStatsRepository
        )
        let restingHeartRateStats = RestingHeartRateStats(
            healthStatsRepository: healthStatsRepository,
            myDayStatsRepository: myDayStatsRepository
        )
        let liveMetricsUseCase = LiveMetricsUseCase(repository: liveMetricsService)
        liveScreenViewModel = LiveScreenViewModel(useCase: liveMetricsUseCase)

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
            startPairingUseCase: startPairingUseCase,
            confirmPairingUseCase: confirmPairingUseCase,
            disconnectUseCase: disconnectUseCase,
            reconnectLastDeviceUseCase: reconnectLastDeviceUseCase
        )
        let dashboardViewModel = DashboardScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            syncPipeline: syncPipeline,
            healthStatsUseCase: dashboardHealthStats,
            myDayStatsUseCase: myDayStats,
            insightsUseCase: healthInsights,
            hrvNightSummaryUseCase: hrvNightSummary
        )
        dashboardScreenViewModel = dashboardViewModel
        syncSettingsScreenViewModel = SyncSettingsScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            syncPipeline: syncPipeline,
            resetSyncedFlagsUseCase: resetSyncedFlagsUseCase
        )
        deviceSettingsScreenViewModel = DeviceSettingsScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            scanStateUseCase: scanStateUseCase,
            disconnectUseCase: disconnectUseCase,
            forgetDeviceUseCase: forgetDeviceUseCase,
            batteryHistoryUseCase: BatteryHistoryUseCase(repository: service),
            reconnectLastDeviceUseCase: reconnectLastDeviceUseCase
        )
        // Created before the import wiring so its reload can be captured
        // by the import's completion closure.
        let insightsViewModel = InsightsScreenViewModel(
            useCase: healthInsights,
            stateUseCase: dashboardStateUseCase
        )
        fitImportViewModel = FitImportViewModel(
            useCase: FitImportUseCase(repository: fitImportService),
            reloadStats: {
                dashboardViewModel.loadHealthStats()
                // A manual import writes the same tables a sync writes:
                // the insights recompute so the tab reflects the new data.
                insightsViewModel.load()
            }
        )
        #if DEBUG
        // The controller's init performs the launch-time restore of the
        // persisted debug-logging toggle; it is retained by the injected
        // closure below for the lifetime of the debug view model.
        let debugLoggingController = DebugLoggingController()
        debugSettingsScreenViewModel = DebugSettingsScreenViewModel(
            persistenceService: persistenceService,
            reloadStats: { dashboardViewModel.loadHealthStats() },
            debugLoggingEnabled: debugLoggingController.isEnabled,
            onDebugLoggingChanged: { debugLoggingController.isEnabled = $0 }
        )
        #endif
        activityDetailScreenViewModel = ActivityDetailScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            graphSeriesUseCase: graphSeries,
            activityDetailUseCase: ActivityDetailUseCase(repository: healthStatsRepository),
            goalsUseCase: UserGoalsUseCase(repository: myDayStatsRepository)
        )
        sleepDetailScreenViewModel = SleepDetailScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            graphSeriesUseCase: graphSeries,
            sleepDetailUseCase: SleepDetailUseCase(repository: myDayStatsRepository)
        )
        stressDetailScreenViewModel = StressDetailScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            myDayStatsUseCase: myDayStats,
            graphSeriesUseCase: graphSeries
        )
        bodyBatteryDetailScreenViewModel = BodyBatteryDetailScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            graphSeriesUseCase: graphSeries
        )
        heartRateDetailScreenViewModel = HeartRateDetailScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            healthStatsUseCase: dashboardHealthStats,
            graphSeriesUseCase: graphSeries,
            restingHeartRateUseCase: restingHeartRateStats,
            liveMetricsUseCase: liveMetricsUseCase,
            hrZonesUseCase: HrZonesUseCase(repository: service)
        )
        hrvDetailScreenViewModel = HrvDetailScreenViewModel(
            stateUseCase: dashboardStateUseCase,
            myDayStatsUseCase: myDayStats,
            graphSeriesUseCase: graphSeries,
            hrvNightSummaryUseCase: hrvNightSummary
        )
        insightsScreenViewModel = insightsViewModel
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
                alertsUseCase: alertsUseCase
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
                alertsUseCase: alertsUseCase
            )
            #endif
        }
    }
}
