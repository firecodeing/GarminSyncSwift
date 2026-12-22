import Combine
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
    private var cancellables: Set<AnyCancellable> = []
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
        state.bluetoothState.sink { [weak self] value in
            guard let self else { return }
            bluetoothState = value
            // Auto-start scanning when Bluetooth powers on while the
            // screen is presented.
            if isScreenActive && value == .poweredOn {
                startScanning()
            }
        }.store(in: &cancellables)
        state.isScanning.sink { [weak self] value in
            self?.isScanning = value
        }.store(in: &cancellables)
        state.discoveredDevices.sink { [weak self] value in
            self?.discoveredDevices = value
        }.store(in: &cancellables)
        state.connectedDevice.sink { [weak self] value in
            guard let self else { return }
            connectedDevice = value
            // Restart scanning when the connection drops while the screen
            // is presented.
            if isScreenActive && value == nil {
                startScanning()
            }
        }.store(in: &cancellables)
        state.error.sink { [weak self] value in
            self?.errorMessage = value.map { $0.localizedMessage }
        }.store(in: &cancellables)
        state.hasLastKnownDevice.sink { [weak self] value in
            self?.hasLastKnownDevice = value
        }.store(in: &cancellables)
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
        startScanningUseCase.execute()
    }

    func stopScanning() {
        stopScanningUseCase.execute()
    }

    func connect(to device: GarminDevice) {
        connectUseCase.execute(to: device)
    }

    func reconnectToLastDevice() {
        reconnectLastDeviceUseCase.execute()
    }

    func dismissError() {
        errorMessage = nil
    }
}
