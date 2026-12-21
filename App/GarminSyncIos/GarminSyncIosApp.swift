import SwiftUI

@MainActor
@main
struct GarminSyncIosApp: App {
    private let scanViewModel: ScanViewModel
    private let dashboardViewModel: DeviceViewModel
    private let liveViewModel: LiveViewModel
    private let insightsViewModel: InsightsViewModel
    private let registrationViewModel: DeviceRegistrationViewModel
    private let backgroundSyncManager: BackgroundSyncManager
    #if DEBUG
    private var persistenceService: SyncPersistenceService?
    #endif
    private let alertPresenter: TransientAlertRepository
    private let legacySyncFlushSetting: LegacySyncFlushSettingUseCaseProtocol

    init() {
        let bleRepository = BLEGarminRepository()
        let fileSyncService = GarminFileSyncService(bleRepository: bleRepository)
        let liveMetricsService = LiveMetricsService(bleRepository: bleRepository)

        // Settings, export directory, and transient alerts (B4, A5, FLAG-9).
        let legacySyncFlushStore = LegacySyncFlushSettingsStore()
        let legacySyncFlushSetting = LegacySyncFlushSettingUseCase(repository: legacySyncFlushStore)
        fileSyncService.legacySyncFlushSettingUseCase = legacySyncFlushSetting
        fileSyncService.fileExportRepository = FileExportDirectoryStore()
        let alertPresenter = TransientAlertPresenter()
        fileSyncService.presentTransientAlertUseCase = PresentTransientAlertUseCase(repository: alertPresenter)
        self.legacySyncFlushSetting = legacySyncFlushSetting
        self.alertPresenter = alertPresenter

        let healthStatsRepository: any HealthStatsRepository
        let myDayStatsRepository: any MyDayStatsRepository
        #if canImport(SwiftData)
        let healthKitService: HealthKitExportService?
        if #available(iOS 17, *) {
            healthKitService = HealthKitExportService()
        } else {
            healthKitService = nil
        }
        if #available(iOS 17, *) {
            let service = SyncPersistenceService(healthKitRepository: healthKitService)
            #if DEBUG
            persistenceService = service
            #endif
            fileSyncService.syncPersistenceService = service
            fileSyncService.healthKitRepository = healthKitService
            healthStatsRepository = service
            myDayStatsRepository = service
        } else {
            #if DEBUG
            persistenceService = nil
            #endif
            healthStatsRepository = NullHealthStatsRepository()
            myDayStatsRepository = NullMyDayStatsRepository()
        }
        #else
        #if DEBUG
        persistenceService = nil
        #endif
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
            fileSyncRepository: fileSyncService
        )
        let syncPipeline = SyncPipelineUseCase(fileSyncRepository: fileSyncService)
        let resetSyncedFlagsUseCase = ResetSyncedFlagsUseCase(repository: fileSyncService)
        let liveSessionUseCase = LiveSessionUseCase(repository: liveMetricsService)
        let dashboardHealthStats = DashboardHealthStats(repository: healthStatsRepository)
        let myDayStats = MyDayStats(repository: myDayStatsRepository)
        let healthInsights = HealthInsights(repository: healthStatsRepository)
        let graphSeries = GraphSeries(
            healthStatsRepository: healthStatsRepository,
            myDayStatsRepository: myDayStatsRepository
        )
        liveViewModel = LiveViewModel(repository: liveMetricsService)

        let registrationStore = DeviceRegistrationStore()
        let deviceRegistrationUseCase = DeviceRegistrationUseCase(store: registrationStore)
        let forgetDeviceUseCase = ForgetDeviceUseCase(store: registrationStore)
        registrationViewModel = DeviceRegistrationViewModel(
            useCase: deviceRegistrationUseCase,
            forgetDeviceUseCase: forgetDeviceUseCase
        )

        scanViewModel = ScanViewModel(
            stateUseCase: scanStateUseCase,
            startScanningUseCase: startScanningUseCase,
            stopScanningUseCase: stopScanningUseCase,
            connectUseCase: connectUseCase,
            reconnectLastDeviceUseCase: reconnectLastDeviceUseCase
        )
        dashboardViewModel = DeviceViewModel(
            stateUseCase: dashboardStateUseCase,
            disconnectUseCase: disconnectUseCase,
            syncPipeline: syncPipeline,
            resetSyncedFlagsUseCase: resetSyncedFlagsUseCase,
            liveSessionUseCase: liveSessionUseCase,
            healthStatsUseCase: dashboardHealthStats,
            myDayStatsUseCase: myDayStats,
            graphSeriesUseCase: graphSeries
        )
        insightsViewModel = InsightsViewModel(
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
                scanViewModel: scanViewModel,
                dashboardViewModel: dashboardViewModel,
                liveViewModel: liveViewModel,
                insightsViewModel: insightsViewModel,
                registrationViewModel: registrationViewModel,
                persistenceService: persistenceService,
                alertPresenter: alertPresenter,
                legacySyncFlushSetting: legacySyncFlushSetting
            )
            #else
            ContentView(
                scanViewModel: scanViewModel,
                dashboardViewModel: dashboardViewModel,
                liveViewModel: liveViewModel,
                insightsViewModel: insightsViewModel,
                registrationViewModel: registrationViewModel,
                alertPresenter: alertPresenter,
                legacySyncFlushSetting: legacySyncFlushSetting
            )
            #endif
        }
    }
}

/// Null repository used when SwiftData is unavailable, so the My Day
/// dashboard shows its placeholders instead of fabricated data. Mirrors
/// the NullHealthStatsRepository fallback pattern.
@MainActor
private final class NullMyDayStatsRepository: MyDayStatsRepository {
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
