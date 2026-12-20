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

        let startScanningUseCase = StartScanning(repository: bleRepository)
        let stopScanningUseCase = StopScanning(repository: bleRepository)
        let connectUseCase = ConnectGarminDevice(repository: bleRepository)
        let disconnectUseCase = DisconnectGarminDevice(repository: bleRepository)

        let scanStateUseCase = ScanStateUsecase(repository: bleRepository)
        let dashboardStateUseCase = DashboardStateUsecase(
            deviceRepository: bleRepository,
            fileSyncRepository: fileSyncService
        )
        let syncPipeline = SyncPipeline(fileSyncRepository: fileSyncService)
        let liveSessionUseCase = LiveSession(repository: liveMetricsService)
        liveViewModel = LiveViewModel(repository: liveMetricsService)

        scanViewModel = ScanViewModel(
            stateUseCase: scanStateUseCase,
            startScanningUseCase: startScanningUseCase,
            stopScanningUseCase: stopScanningUseCase,
            connectUseCase: connectUseCase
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
