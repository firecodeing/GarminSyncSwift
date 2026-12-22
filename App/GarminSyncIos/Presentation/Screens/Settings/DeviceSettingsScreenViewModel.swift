import Combine
import Foundation

@MainActor
final class DeviceSettingsScreenViewModel: ObservableObject {
    @Published var connectionState: GarminConnectionState = .disconnected
    @Published var connectedDevice: GarminDevice?
    @Published var batteryLevel: Int?

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let disconnectUseCase: DisconnectGarminDeviceUseCaseProtocol
    private let forgetDeviceUseCase: ForgetDeviceUseCaseProtocol
    private var cancellables: Set<AnyCancellable> = []

    init(
        stateUseCase: DashboardStateUseCaseProtocol,
        disconnectUseCase: DisconnectGarminDeviceUseCaseProtocol,
        forgetDeviceUseCase: ForgetDeviceUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.disconnectUseCase = disconnectUseCase
        self.forgetDeviceUseCase = forgetDeviceUseCase
        let state = stateUseCase.execute()
        state.connectionState.sink { [weak self] value in
            self?.connectionState = value
        }.store(in: &cancellables)
        state.connectedDevice.sink { [weak self] value in
            self?.connectedDevice = value
        }.store(in: &cancellables)
        state.batteryLevel.sink { [weak self] value in
            self?.batteryLevel = value
        }.store(in: &cancellables)
    }

    var deviceName: String {
        connectedDevice?.name ?? String(localized: "Unknown Device")
    }

    var deviceUUID: String {
        connectedDevice?.id.uuidString ?? "—"
    }

    var connectionStatus: String {
        ConnectionStateMapper.statusLabel(for: connectionState)
    }

    var batteryText: String {
        guard let level = batteryLevel else { return "—" }
        return String(format: NSLocalizedString("%d%%", comment: ""), level)
    }

    func disconnect() {
        disconnectUseCase.execute()
    }

    func forgetDevice() {
        disconnectUseCase.execute()
        forgetDeviceUseCase.execute()
    }
}
