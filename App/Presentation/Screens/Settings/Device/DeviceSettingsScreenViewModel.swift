import Domain
import Foundation

@MainActor
public final class DeviceSettingsScreenViewModel: ObservableObject {
    @Published var connectionState: GarminConnectionState = .disconnected
    @Published var connectedDevice: GarminDevice?
    @Published var batteryLevel: Int?

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let disconnectUseCase: DisconnectGarminDeviceUseCaseProtocol
    private let forgetDeviceUseCase: ForgetDeviceUseCaseProtocol
    /// Structured subscriptions to the state streams; cancelled with the
    /// view model. Each loop body writes `@Published` state, so the tasks
    /// keep the inherited Main-actor entry.
    private var stateTasks: [Task<Void, Never>] = []

    public init(
        stateUseCase: DashboardStateUseCaseProtocol,
        disconnectUseCase: DisconnectGarminDeviceUseCaseProtocol,
        forgetDeviceUseCase: ForgetDeviceUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.disconnectUseCase = disconnectUseCase
        self.forgetDeviceUseCase = forgetDeviceUseCase
        let state = stateUseCase.execute()
        stateTasks.append(Task { [weak self] in
            for await value in state.connectionState {
                self?.connectionState = value
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.connectedDevice {
                self?.connectedDevice = value
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.batteryLevel {
                self?.batteryLevel = value
            }
        })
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
        let useCase = disconnectUseCase
        Task { @concurrent in
            await useCase.execute()
        }
    }

    func forgetDevice() {
        let disconnect = disconnectUseCase
        let forget = forgetDeviceUseCase
        Task { @concurrent in
            await disconnect.execute()
            await forget.execute()
        }
    }
}
