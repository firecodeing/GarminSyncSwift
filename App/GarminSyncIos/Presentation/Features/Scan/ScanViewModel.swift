import Combine

@MainActor
final class ScanViewModel: ObservableObject {
    @Published var bluetoothState: BluetoothState = .unknown
    @Published var isScanning = false
    @Published var discoveredDevices: [GarminDevice] = []
    @Published var errorMessage: String?

    private let startScanningUseCase: StartScanningUseCase
    private let stopScanningUseCase: StopScanningUseCase
    private let connectUseCase: ConnectGarminDeviceUseCase
    private var cancellables: Set<AnyCancellable> = []

    init(
        repository: GarminDeviceRepository,
        startScanningUseCase: StartScanningUseCase,
        stopScanningUseCase: StopScanningUseCase,
        connectUseCase: ConnectGarminDeviceUseCase
    ) {
        self.startScanningUseCase = startScanningUseCase
        self.stopScanningUseCase = stopScanningUseCase
        self.connectUseCase = connectUseCase
        repository.bluetoothState.sink { [weak self] value in
            self?.bluetoothState = value
        }.store(in: &cancellables)
        repository.isScanning.sink { [weak self] value in
            self?.isScanning = value
        }.store(in: &cancellables)
        repository.discoveredDevices.sink { [weak self] value in
            self?.discoveredDevices = value
        }.store(in: &cancellables)
        repository.errorMessage.sink { [weak self] value in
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
