import Combine

@MainActor
final class ScanViewModel: ObservableObject {
    @Published var bluetoothState: BluetoothState = .unknown
    @Published var isScanning = false
    @Published var discoveredDevices: [GarminDevice] = []
    @Published var errorMessage: String?

    private let stateUseCase: ScanStateUseCase
    private let startScanningUseCase: StartScanningUseCase
    private let stopScanningUseCase: StopScanningUseCase
    private let connectUseCase: ConnectGarminDeviceUseCase
    private var cancellables: Set<AnyCancellable> = []

    init(
        stateUseCase: ScanStateUseCase,
        startScanningUseCase: StartScanningUseCase,
        stopScanningUseCase: StopScanningUseCase,
        connectUseCase: ConnectGarminDeviceUseCase
    ) {
        self.stateUseCase = stateUseCase
        self.startScanningUseCase = startScanningUseCase
        self.stopScanningUseCase = stopScanningUseCase
        self.connectUseCase = connectUseCase
        stateUseCase.bluetoothState.sink { [weak self] value in
            self?.bluetoothState = value
        }.store(in: &cancellables)
        stateUseCase.isScanning.sink { [weak self] value in
            self?.isScanning = value
        }.store(in: &cancellables)
        stateUseCase.discoveredDevices.sink { [weak self] value in
            self?.discoveredDevices = value
        }.store(in: &cancellables)
        stateUseCase.errorMessage.sink { [weak self] value in
            self?.errorMessage = value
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

    func dismissError() {
        errorMessage = nil
    }
}
