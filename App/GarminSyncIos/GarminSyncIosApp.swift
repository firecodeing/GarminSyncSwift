import SwiftUI

@MainActor
@main
struct GarminSyncIosApp: App {
    private let scanViewModel: ScanViewModel
    private let dashboardViewModel: DeviceViewModel
    private let liveViewModel: LiveViewModel
    private let registrationViewModel: DeviceRegistrationViewModel
    private let backgroundSyncManager: BackgroundSyncManager
    private var persistenceService: SyncPersistenceService?

    init() {
        let bleRepository = BLEGarminRepository()
        let fileSyncService = GarminFileSyncService(bleRepository: bleRepository)
        let liveMetricsService = LiveMetricsService(bleRepository: bleRepository)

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
            persistenceService = service
            fileSyncService.syncPersistenceService = service
            fileSyncService.healthKitRepository = healthKitService
            healthStatsRepository = service
            myDayStatsRepository = service
        } else {
            persistenceService = nil
            healthStatsRepository = NullHealthStatsRepository()
            myDayStatsRepository = NullMyDayStatsRepository()
        }
        #else
        persistenceService = nil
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
        let liveSessionUseCase = LiveSessionUseCase(repository: liveMetricsService)
        let dashboardHealthStats = DashboardHealthStats(repository: healthStatsRepository)
        let myDayStats = MyDayStats(repository: myDayStatsRepository)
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
            liveSessionUseCase: liveSessionUseCase,
            healthStatsUseCase: dashboardHealthStats,
            myDayStatsUseCase: myDayStats
        )
        backgroundSyncManager = BackgroundSyncManager(
            repository: bleRepository,
            store: registrationStore
        )
        backgroundSyncManager.scheduleBackgroundSync()
    }

    var body: some Scene {
        WindowGroup {
            ContentView(
                scanViewModel: scanViewModel,
                dashboardViewModel: dashboardViewModel,
                liveViewModel: liveViewModel,
                registrationViewModel: registrationViewModel,
                persistenceService: persistenceService
            )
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
