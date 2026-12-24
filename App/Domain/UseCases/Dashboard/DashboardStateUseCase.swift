import Foundation
import Synchronization

public struct DashboardStateSnapshot {
    public let connectionState: AsyncStream<GarminConnectionState>
    public let connectedDevice: AsyncStream<GarminDevice?>
    public let bluetoothState: AsyncStream<BluetoothState>
    /// The device whose persisted data the dashboard and insights render:
    /// the connected watch, or — while nothing is connected — the last
    /// known device retained in the registration store.
    public let dataDeviceId: AsyncStream<String?>
    public let error: AsyncStream<GarminSyncError?>
    public let syncState: AsyncStream<GarminSyncState>
    public let discoveredFiles: AsyncStream<[GarminSyncFile]>
    public let downloadProgress: AsyncStream<DownloadProgress?>
    public let batteryLevel: AsyncStream<Int?>
    public let lastSyncDate: AsyncStream<Date?>
}

// sourcery: AutoMockable
public protocol DashboardStateUseCaseProtocol: Sendable {
    func execute() -> DashboardStateSnapshot
}

// sourcery: AutoMockable
public struct DashboardStateUseCase: DashboardStateUseCaseProtocol {
    private let deviceRepository: any GarminDeviceRepository
    private let fileSyncRepository: any GarminFileSyncRepository
    private let registrationRepository: any DeviceRegistrationRepository

    public init(
        deviceRepository: any GarminDeviceRepository,
        fileSyncRepository: any GarminFileSyncRepository,
        registrationRepository: any DeviceRegistrationRepository
    ) {
        self.deviceRepository = deviceRepository
        self.fileSyncRepository = fileSyncRepository
        self.registrationRepository = registrationRepository
    }

    public func execute() -> DashboardStateSnapshot {
        // The data device is the connected watch's id when one is
        // connected, otherwise the retained last known id, so offline
        // screens can query persistence for the last synced device.
        let dataDeviceId = combineLatest(
            deviceRepository.connectedDevice,
            registrationRepository.lastConnectedDeviceIdStream
        ) { connected, lastId in
            connected?.id.uuidString ?? lastId?.uuidString
        }
        return DashboardStateSnapshot(
            connectionState: deviceRepository.connectionState,
            connectedDevice: deviceRepository.connectedDevice,
            bluetoothState: deviceRepository.bluetoothState,
            dataDeviceId: dataDeviceId,
            error: deviceRepository.error,
            syncState: fileSyncRepository.syncState,
            discoveredFiles: fileSyncRepository.discoveredFiles,
            downloadProgress: fileSyncRepository.downloadProgress,
            batteryLevel: fileSyncRepository.batteryLevel,
            lastSyncDate: fileSyncRepository.lastSyncDate
        )
    }
}

/// Merges two async streams with `combineLatest` semantics: whenever either
/// input yields, the output yields the transform of the latest values of
/// both. Both inputs replay their current value on subscription, so the
/// first output follows immediately — like the replaced Combine
/// `combineLatest`.
private func combineLatest<A: Sendable, B: Sendable, Output: Sendable>(
    _ a: AsyncStream<A>,
    _ b: AsyncStream<B>,
    transform: @escaping @Sendable (A, B) -> Output
) -> AsyncStream<Output> {
    AsyncStream { continuation in
        let box = CombineLatestBox(continuation: continuation, transform: transform)
        Task { @concurrent in
            for await value in a {
                box.receiveA(value)
            }
        }
        Task { @concurrent in
            for await value in b {
                box.receiveB(value)
            }
        }
    }
}

/// Thread-safe state for ``combineLatest``: the latest value of each input
/// plus the output continuation, guarded by a mutex so the two subscription
/// tasks can yield from any thread.
private final class CombineLatestBox<A: Sendable, B: Sendable, Output: Sendable>: Sendable {
    private struct State {
        var latestA: A? = nil
        var latestB: B? = nil
    }

    private let mutex = Mutex<State>(State())
    private let continuation: AsyncStream<Output>.Continuation
    private let transform: @Sendable (A, B) -> Output

    init(
        continuation: AsyncStream<Output>.Continuation,
        transform: @escaping @Sendable (A, B) -> Output
    ) {
        self.continuation = continuation
        self.transform = transform
    }

    func receiveA(_ value: A) {
        mutex.withLock { state in
            state.latestA = value
            guard let latestB = state.latestB else { return }
            continuation.yield(transform(value, latestB))
        }
    }

    func receiveB(_ value: B) {
        mutex.withLock { state in
            state.latestB = value
            guard let latestA = state.latestA else { return }
            continuation.yield(transform(latestA, value))
        }
    }
}
