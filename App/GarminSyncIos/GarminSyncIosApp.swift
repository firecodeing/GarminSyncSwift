import SwiftUI

@MainActor
@main
struct GarminSyncIosApp: App {
    private let scanViewModel: ScanViewModel
    private let dashboardViewModel: DashboardViewModel
    private let backgroundSyncManager: BackgroundSyncManager

    init() {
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
        } else {
            persistenceService = nil
        }
        #endif
        let repository = BLEGarminRepository()
        #if canImport(SwiftData)
        if #available(iOS 17, *) {
            repository.syncPersistenceService = persistenceService
            repository.healthKitRepository = healthKitService
        }
        #endif
        let startScanningUseCase = StartScanning(repository: repository)
        let stopScanningUseCase = StopScanning(repository: repository)
        let connectUseCase = ConnectGarminDevice(repository: repository)
        let disconnectUseCase = DisconnectGarminDevice(repository: repository)
        let fileListUseCase = RequestGarminFileList(repository: repository)
        scanViewModel = ScanViewModel(
            repository: repository,
            startScanningUseCase: startScanningUseCase,
            stopScanningUseCase: stopScanningUseCase,
            connectUseCase: connectUseCase
        )
        dashboardViewModel = DashboardViewModel(
            deviceRepository: repository,
            fileSyncRepository: repository,
            disconnectUseCase: disconnectUseCase,
            requestFileListUseCase: fileListUseCase
        )
        backgroundSyncManager = BackgroundSyncManager(repository: repository)
        backgroundSyncManager.scheduleBackgroundSync()
    }

    var body: some Scene {
        WindowGroup {
            ContentView(scanViewModel: scanViewModel, dashboardViewModel: dashboardViewModel)
        }
    }
}
