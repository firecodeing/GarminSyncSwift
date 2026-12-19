import SwiftUI

@MainActor
@main
struct GarminSyncIosApp: App {
    private let scanViewModel: ScanViewModel
    private let dashboardViewModel: DashboardViewModel
    private let backgroundSyncManager: BackgroundSyncManager

    init() {
        let bleRepository = BLEGarminRepository()
        let fileSyncService = GarminFileSyncService(bleRepository: bleRepository)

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
        let fileListUseCase = RequestGarminFileList(repository: fileSyncService)

        let scanStateUseCase = ScanStateUseCaseImpl(repository: bleRepository)
        let dashboardStateUseCase = DashboardStateUseCaseImpl(
            deviceRepository: bleRepository,
            fileSyncRepository: fileSyncService
        )

        scanViewModel = ScanViewModel(
            stateUseCase: scanStateUseCase,
            startScanningUseCase: startScanningUseCase,
            stopScanningUseCase: stopScanningUseCase,
            connectUseCase: connectUseCase
        )
        dashboardViewModel = DashboardViewModel(
            stateUseCase: dashboardStateUseCase,
            disconnectUseCase: disconnectUseCase,
            requestFileListUseCase: fileListUseCase
        )
        backgroundSyncManager = BackgroundSyncManager(repository: bleRepository)
        backgroundSyncManager.scheduleBackgroundSync()
    }

    var body: some Scene {
        WindowGroup {
            ContentView(scanViewModel: scanViewModel, dashboardViewModel: dashboardViewModel)
        }
    }
}
