import Foundation

public struct ScanStateSnapshot {
    public let bluetoothState: AsyncStream<BluetoothState>
    public let isScanning: AsyncStream<Bool>
    public let discoveredDevices: AsyncStream<[GarminDevice]>
    public let connectedDevice: AsyncStream<GarminDevice?>
    public let connectionState: AsyncStream<GarminConnectionState>
    public let error: AsyncStream<GarminSyncError?>
    public let hasLastKnownDevice: AsyncStream<Bool>
    public let pairingState: AsyncStream<GarminPairingState>
}

// sourcery: AutoMockable
public protocol ScanStateUseCaseProtocol: Sendable {
    func execute() -> ScanStateSnapshot
}

// sourcery: AutoMockable
public struct ScanStateUseCase: ScanStateUseCaseProtocol {
    private let repository: any GarminDeviceRepository

    public init(repository: any GarminDeviceRepository) {
        self.repository = repository
    }

    public func execute() -> ScanStateSnapshot {
        ScanStateSnapshot(
            bluetoothState: repository.bluetoothState,
            isScanning: repository.isScanning,
            discoveredDevices: repository.discoveredDevices,
            connectedDevice: repository.connectedDevice,
            connectionState: repository.connectionState,
            error: repository.error,
            hasLastKnownDevice: repository.hasLastKnownDevice,
            pairingState: repository.pairingState
        )
    }
}
