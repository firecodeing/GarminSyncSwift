import Foundation

@MainActor
final class ScanScreenViewModel: ObservableObject {
    @Published var bluetoothState: BluetoothState = .unknown
    @Published var isScanning = false
    @Published var discoveredDevices: [GarminDevice] = []
    @Published var connectedDevice: GarminDevice?
    @Published var errorMessage: String?
    @Published var hasLastKnownDevice = false

    private let stateUseCase: ScanStateUseCaseProtocol
    private let startScanningUseCase: StartScanningUseCaseProtocol
    private let stopScanningUseCase: StopScanningUseCaseProtocol
    private let connectUseCase: ConnectGarminDeviceUseCaseProtocol
    private let reconnectLastDeviceUseCase: ReconnectLastDeviceUseCaseProtocol
    /// Structured subscriptions to the state streams; cancelled with the
    /// view model. Each loop body writes `@Published` state, so the tasks
    /// keep the inherited Main-actor entry.
    private var stateTasks: [Task<Void, Never>] = []
    /// Whether the scan screen is currently presented; the lifecycle
    /// decisions below are gated on it so background state changes do not
    /// start or stop scanning.
    private var isScreenActive = false

    init(
        stateUseCase: ScanStateUseCaseProtocol,
        startScanningUseCase: StartScanningUseCaseProtocol,
        stopScanningUseCase: StopScanningUseCaseProtocol,
        connectUseCase: ConnectGarminDeviceUseCaseProtocol,
        reconnectLastDeviceUseCase: ReconnectLastDeviceUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.startScanningUseCase = startScanningUseCase
        self.stopScanningUseCase = stopScanningUseCase
        self.connectUseCase = connectUseCase
        self.reconnectLastDeviceUseCase = reconnectLastDeviceUseCase
        let state = stateUseCase.execute()
        stateTasks.append(Task { [weak self] in
            for await value in state.bluetoothState {
                guard let self else { break }
                self.bluetoothState = value
                // Auto-start scanning when Bluetooth powers on while the
                // screen is presented.
                if self.isScreenActive && value == .poweredOn {
                    await self.startScanningUseCase.execute()
                }
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.isScanning {
                self?.isScanning = value
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.discoveredDevices {
                self?.discoveredDevices = value
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.connectedDevice {
                guard let self else { break }
                self.connectedDevice = value
                // Restart scanning when the connection drops while the
                // screen is presented.
                if self.isScreenActive && value == nil {
                    await self.startScanningUseCase.execute()
                }
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.error {
                self?.errorMessage = value.map { $0.localizedMessage }
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.hasLastKnownDevice {
                self?.hasLastKnownDevice = value
            }
        })
    }

    /// Called when the scan screen appears.
    func appear() {
        isScreenActive = true
    }

    /// Called when the scan screen disappears: stops scanning and
    /// reconnects to the last known device when a scan was running without
    /// a connection.
    func disappear() {
        isScreenActive = false
        let wasScanning = isScanning
        stopScanning()
        if connectedDevice == nil && wasScanning && hasLastKnownDevice {
            reconnectToLastDevice()
        }
    }

    func startScanning() {
        let useCase = startScanningUseCase
        Task { @concurrent in
            await useCase.execute()
        }
    }

    func stopScanning() {
        let useCase = stopScanningUseCase
        Task { @concurrent in
            await useCase.execute()
        }
    }

    func connect(to device: GarminDevice) {
        let useCase = connectUseCase
        Task { @concurrent in
            await useCase.execute(to: device)
        }
    }

    func reconnectToLastDevice() {
        let useCase = reconnectLastDeviceUseCase
        Task { @concurrent in
            await useCase.execute()
        }
    }

    func dismissError() {
        errorMessage = nil
    }
}
