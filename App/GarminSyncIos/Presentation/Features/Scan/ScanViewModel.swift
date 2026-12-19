//
//  ScanViewModel.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

import Combine

@MainActor
final class ScanViewModel: ObservableObject {
    @Published var bluetoothState: BluetoothState = .unknown
    @Published var isScanning = false
    @Published var discoveredDevices: [GarminDevice] = []
    @Published var errorMessage: String?

    private let scanUseCase: ScanForGarminDevicesUseCase
    private let connectUseCase: ConnectGarminDeviceUseCase
    private var cancellables: Set<AnyCancellable> = []

    init(scanUseCase: ScanForGarminDevicesUseCase, connectUseCase: ConnectGarminDeviceUseCase) {
        self.scanUseCase = scanUseCase
        self.connectUseCase = connectUseCase
        scanUseCase.bluetoothState.sink { [weak self] value in
            self?.bluetoothState = value
        }.store(in: &cancellables)
        scanUseCase.isScanning.sink { [weak self] value in
            self?.isScanning = value
        }.store(in: &cancellables)
        scanUseCase.discoveredDevices.sink { [weak self] value in
            self?.discoveredDevices = value
        }.store(in: &cancellables)
        connectUseCase.errorMessage.sink { [weak self] value in
            self?.errorMessage = value
        }.store(in: &cancellables)
    }

    func start() {
        scanUseCase.start()
    }

    func startScanning() {
        scanUseCase.startScanning()
    }

    func stopScanning() {
        scanUseCase.stopScanning()
    }

    func connect(to device: GarminDevice) {
        connectUseCase.connect(to: device)
    }

    func dismissError() {
        errorMessage = nil
    }
}
