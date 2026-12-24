import Domain
import Foundation

@MainActor
public final class DeviceSettingsScreenViewModel: ObservableObject {
    @Published var connectionState: GarminConnectionState = .disconnected
    @Published var connectedDevice: GarminDevice?
    @Published var batteryLevel: Int?
    @Published var hasLastKnownDevice = false

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let disconnectUseCase: DisconnectGarminDeviceUseCaseProtocol
    private let forgetDeviceUseCase: ForgetDeviceUseCaseProtocol
    private let reconnectLastDeviceUseCase: ReconnectLastDeviceUseCaseProtocol
    /// Structured subscriptions to the state streams; cancelled with the
    /// view model. Each loop body writes `@Published` state, so the tasks
    /// keep the inherited Main-actor entry.
    private var stateTasks: [Task<Void, Never>] = []

    public init(
        stateUseCase: DashboardStateUseCaseProtocol,
        scanStateUseCase: ScanStateUseCaseProtocol,
        disconnectUseCase: DisconnectGarminDeviceUseCaseProtocol,
        forgetDeviceUseCase: ForgetDeviceUseCaseProtocol,
        reconnectLastDeviceUseCase: ReconnectLastDeviceUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.disconnectUseCase = disconnectUseCase
        self.forgetDeviceUseCase = forgetDeviceUseCase
        self.reconnectLastDeviceUseCase = reconnectLastDeviceUseCase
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
        let scanState = scanStateUseCase.execute()
        stateTasks.append(Task { [weak self] in
            for await value in scanState.hasLastKnownDevice {
                self?.hasLastKnownDevice = value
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

    /// The SF Symbol for the battery row, with the fallback moved out of
    /// the view.
    var batterySymbolName: String {
        guard let level = batteryLevel else { return "battery.100" }
        return BatterySymbolMapper.batterySymbol(for: level)
    }

    /// Whether any device is known: connected right now or remembered from
    /// a previous connection. Gates the connection-action section so it
    /// never renders empty.
    var hasKnownDevice: Bool {
        connectedDevice != nil || hasLastKnownDevice
    }

    /// The first section offers the scan flow while nothing is connected.
    var showsScanForDevicesAction: Bool {
        connectedDevice == nil
    }

    /// The first section offers the change-device flow while connected.
    var showsChangeDeviceAction: Bool {
        connectedDevice != nil
    }

    var showsDisconnectAction: Bool {
        connectedDevice != nil
    }

    var showsConnectAction: Bool {
        hasKnownDevice && connectedDevice == nil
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

    /// Reconnects to the last known device (the "Connect" action).
    func reconnect() {
        let useCase = reconnectLastDeviceUseCase
        Task { @concurrent in
            await useCase.execute()
        }
    }
}
