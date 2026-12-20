import SwiftUI

@MainActor
@main
struct GarminSyncIosApp: App {
    private let scanViewModel: ScanViewModel
    private let dashboardViewModel: DashboardViewModel
    private let liveViewModel: LiveViewModel
    private let backgroundSyncManager: BackgroundSyncManager

    init() {
        let bleRepository = BLEGarminRepository()
        let fileSyncService = GarminFileSyncService(bleRepository: bleRepository)
        let liveMetricsService = LiveMetricsService(bleRepository: bleRepository)

        #if canImport(SwiftData)
        let healthKitService: HealthKitExportService?
        if #available(iOS 17, *) {
            healthKitService = HealthKitExportService()
        } else {
            healthKitService = nil
        }
        let persistenceService: SyncPersistenceService?
        if #available(iOS 17, *) {
            persistenceService = SyncPersistenceService(healthKitRepository: healthKitService)
            fileSyncService.syncPersistenceService = persistenceService
            fileSyncService.healthKitRepository = healthKitService
        }
        #endif

        let startScanningUseCase = StartScanningUseCase(repository: bleRepository)
        let stopScanningUseCase = StopScanningUseCase(repository: bleRepository)
        let connectUseCase = ConnectGarminDeviceUseCase(repository: bleRepository)
        let disconnectUseCase = DisconnectGarminDeviceUseCase(repository: bleRepository)
        let reconnectLastDeviceUseCase = ReconnectLastDevice(repository: bleRepository)

        let scanStateUseCase = ScanStateUseCase(repository: bleRepository)
        let dashboardStateUseCase = DashboardStateUseCase(
            deviceRepository: bleRepository,
            fileSyncRepository: fileSyncService
        )
        let syncPipeline = SyncPipeline(fileSyncRepository: fileSyncService)
        let liveSessionUseCase = LiveSessionUseCase(repository: liveMetricsService)
        liveViewModel = LiveViewModel(repository: liveMetricsService)

        scanViewModel = ScanViewModel(
            stateUseCase: scanStateUseCase,
            startScanningUseCase: startScanningUseCase,
            stopScanningUseCase: stopScanningUseCase,
            connectUseCase: connectUseCase,
            reconnectLastDeviceUseCase: reconnectLastDeviceUseCase
        )
        dashboardViewModel = DashboardViewModel(
            stateUseCase: dashboardStateUseCase,
            disconnectUseCase: disconnectUseCase,
            syncPipeline: syncPipeline,
            liveSessionUseCase: liveSessionUseCase
        )
        backgroundSyncManager = BackgroundSyncManager(repository: bleRepository)
        backgroundSyncManager.scheduleBackgroundSync()
    }

    var body: some Scene {
        WindowGroup {
            ContentView(
                scanViewModel: scanViewModel,
                dashboardViewModel: dashboardViewModel,
                liveViewModel: liveViewModel
            )
        }
    }
}
