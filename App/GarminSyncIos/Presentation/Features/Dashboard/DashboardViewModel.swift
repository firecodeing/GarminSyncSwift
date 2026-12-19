//
//  DashboardViewModel.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

import Combine
import Foundation

@MainActor
final class DashboardViewModel: ObservableObject {
    @Published var connectionState: GarminConnectionState = .disconnected
    @Published var connectedDevice: GarminDevice?
    @Published var syncState: GarminSyncState = .idle
    @Published var discoveredFiles: [GarminSyncFile] = []
    @Published var errorMessage: String?

    private let connectUseCase: ConnectGarminDeviceUseCase
    private let fileListUseCase: RequestGarminFileListUseCase
    private var cancellables: Set<AnyCancellable> = []

    init(connectUseCase: ConnectGarminDeviceUseCase, fileListUseCase: RequestGarminFileListUseCase) {
        self.connectUseCase = connectUseCase
        self.fileListUseCase = fileListUseCase
        connectUseCase.connectionState.sink { [weak self] value in
            self?.connectionState = value
            if value == .connected {
                self?.requestFileListIfEnabled()
            }
        }.store(in: &cancellables)
        connectUseCase.connectedDevice.sink { [weak self] value in
            self?.connectedDevice = value
        }.store(in: &cancellables)
        connectUseCase.errorMessage.sink { [weak self] value in
            self?.errorMessage = value
        }.store(in: &cancellables)
        fileListUseCase.syncState.sink { [weak self] value in
            self?.syncState = value
        }.store(in: &cancellables)
        fileListUseCase.discoveredFiles.sink { [weak self] value in
            self?.discoveredFiles = value
        }.store(in: &cancellables)
    }

    func disconnect() {
        connectUseCase.disconnect()
    }

    func dismissError() {
        errorMessage = nil
    }

    private func requestFileListIfEnabled() {
        guard syncOnConnect else { return }
        fileListUseCase.requestFileList()
    }

    private var syncOnConnect: Bool {
        guard UserDefaults.standard.object(forKey: "syncOnConnect") != nil else { return true }
        return UserDefaults.standard.bool(forKey: "syncOnConnect")
    }
}
