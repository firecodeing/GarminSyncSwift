import SwiftUI

@MainActor
@main
struct GarminSyncIosApp: App {
    private let scanViewModel: ScanViewModel
    private let dashboardViewModel: DashboardViewModel
    private let backgroundSyncManager: BackgroundSyncManager

    init() {
        let repository = BLEGarminRepository()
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
