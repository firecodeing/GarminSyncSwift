import SwiftUI

@MainActor
@main
struct GarminSyncIosApp: App {
    private let scanViewModel: ScanViewModel
    private let dashboardViewModel: DeviceViewModel
    private let liveViewModel: LiveViewModel
    private let registrationViewModel: DeviceRegistrationViewModel
    private let backgroundSyncManager: BackgroundSyncManager

    init() {
        let bleRepository = BLEGarminRepository()
        let fileSyncService = GarminFileSyncService(bleRepository: bleRepository)
        let liveMetricsService = LiveMetricsService(bleRepository: bleRepository)

        let healthStatsRepository: any HealthStatsRepository
        #if canImport(SwiftData)
        let healthKitService: HealthKitExportService?
        if #available(iOS 17, *) {
            healthKitService = HealthKitExportService()
        } else {
            healthKitService = nil
        }
        if #available(iOS 17, *) {
            let persistenceService = SyncPersistenceService(healthKitRepository: healthKitService)
            fileSyncService.syncPersistenceService = persistenceService
            fileSyncService.healthKitRepository = healthKitService
            healthStatsRepository = persistenceService
        } else {
            healthStatsRepository = NullHealthStatsRepository()
        }
        #else
        healthStatsRepository = NullHealthStatsRepository()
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
            healthStatsUseCase: dashboardHealthStats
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
                registrationViewModel: registrationViewModel
            )
        }
    }
}
