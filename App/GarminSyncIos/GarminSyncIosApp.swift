//
//  GarminSyncIosApp.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

import SwiftUI

@MainActor
@main
struct GarminSyncIosApp: App {
    private let scanViewModel: ScanViewModel
    private let dashboardViewModel: DashboardViewModel

    init() {
        let repository = BLEGarminRepository()
        let scanUseCase = ScanForGarminDevices(repository: repository)
        let connectUseCase = ConnectGarminDevice(repository: repository)
        let fileListUseCase = RequestGarminFileList(repository: repository)
        scanViewModel = ScanViewModel(scanUseCase: scanUseCase, connectUseCase: connectUseCase)
        dashboardViewModel = DashboardViewModel(connectUseCase: connectUseCase, fileListUseCase: fileListUseCase)
    }

    var body: some Scene {
        WindowGroup {
            ContentView(scanViewModel: scanViewModel, dashboardViewModel: dashboardViewModel)
        }
    }
}
