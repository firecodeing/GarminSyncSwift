import Combine
import Foundation

@MainActor
final class ScanViewModel: ObservableObject {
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
            self?.bluetoothState = value
        }.store(in: &cancellables)
        state.isScanning.sink { [weak self] value in
            self?.isScanning = value
        }.store(in: &cancellables)
        state.discoveredDevices.sink { [weak self] value in
            self?.discoveredDevices = value
        }.store(in: &cancellables)
        state.connectedDevice.sink { [weak self] value in
            self?.connectedDevice = value
        }.store(in: &cancellables)
        state.error.sink { [weak self] value in
            self?.errorMessage = value.map { $0.localizedMessage }
        }.store(in: &cancellables)
        state.hasLastKnownDevice.sink { [weak self] value in
            self?.hasLastKnownDevice = value
        }.store(in: &cancellables)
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
