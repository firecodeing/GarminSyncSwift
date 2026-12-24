import BackgroundTasks
import Domain
import Foundation

/// Coordinates background refresh with the BLE and sync executors.
///
/// Not Main-actor-isolated: the refresh handler runs on a dedicated serial
/// queue (off the Main actor), the connection subscription and the 25 s
/// timeout wait run in `Task { @concurrent }` scopes, and the
/// `BGAppRefreshTask` object — which is not `Sendable` — stays confined to
/// the handler queue, reached from concurrent tasks through
/// ``BackgroundTaskHandle``. `BGAppRefreshTask.setTaskCompleted` is not
/// UI-owned, so it needs no Main-actor hop.
public final class BackgroundSyncManager {
    public static let taskIdentifier = "com.garminsync.GarminSyncIos.backgroundSync"

    private let repository: any GarminDeviceRepository
    private let store: any DeviceRegistrationRepository
    private let scheduler: any BackgroundTaskSchedulerProtocol
    /// Serial queue the refresh handler runs on; the non-Sendable
    /// `BGAppRefreshTask` object is confined here.
    private let handlerQueue = DispatchQueue(label: "com.garminsync.backgroundsync")

    public init(
        repository: any GarminDeviceRepository,
        store: any DeviceRegistrationRepository,
        scheduler: any BackgroundTaskSchedulerProtocol = BGTaskSchedulerWrapper()
    ) {
        self.repository = repository
        self.store = store
        self.scheduler = scheduler
        scheduler.register(forTaskWithIdentifier: Self.taskIdentifier, using: handlerQueue) { [weak self] task in
            guard let self, let task = task as? BGAppRefreshTask else { return }
            self.handleBackgroundTask(task)
        }
        // Replaces the Combine sink: only a real connection updates the
        // persisted identity; disconnects and app launches (the stream's
        // initial nil) must not erase the stored id. The registration flag,
        // however, flips only once the connection is fully established
        // (`connectionState == .connected`, the GFDI-ready transition): the
        // first `connectedDevice` yield fires at BLE `didConnect`, while the
        // link is still pairing — registering then would eject the scan
        // screen mid-pairing. The subscription tasks capture only `Sendable`
        // values.
        Task { @concurrent in
            for await device in repository.connectedDevice {
                guard let device else { continue }
                await store.updateLastConnectedDevice(device)
            }
        }
        Task { @concurrent in
            for await state in repository.connectionState {
                guard state == .connected else { continue }
                await store.markDeviceRegistered()
            }
        }
    }

    public var lastConnectedDeviceId: UUID? {
        get { store.lastConnectedDeviceId }
        set { store.lastConnectedDeviceId = newValue }
    }

    public func scheduleBackgroundSync() {
        let request = BGAppRefreshTaskRequest(identifier: Self.taskIdentifier)
        do {
            try scheduler.submit(request)
        } catch {
            print("Failed to schedule background sync: \(error)")
        }
    }

    public func cancelBackgroundSync() {
        scheduler.cancel(taskRequestWithIdentifier: Self.taskIdentifier)
    }

    /// Runs on `handlerQueue` (off the Main actor); the task object is
    /// confined to this queue because `BGAppRefreshTask` is not `Sendable`.
    private func handleBackgroundTask(_ task: BGAppRefreshTask) {
        scheduleBackgroundSync()
        guard let deviceId = store.lastConnectedDeviceId else {
            task.setTaskCompleted(success: true)
            return
        }
        let device = GarminDevice(id: deviceId, name: nil)
        // Capture only the `Sendable` repository existential, never `self`.
        let deviceRepository = repository
        let handle = BackgroundTaskHandle(queue: handlerQueue, task: task)
        // 25 s timeout: the sleep runs off the Main actor (`@concurrent`);
        // the completion is delivered back to the handler queue.
        let timeout = Task { @concurrent in
            try? await Task.sleep(for: .seconds(25))
            guard !Task.isCancelled else { return }
            handle.complete(success: false)
        }
        Task { @concurrent in
            await deviceRepository.connect(to: device)
            for await state in deviceRepository.connectionState {
                guard state == .connected || state == .disconnected else { continue }
                timeout.cancel()
                handle.complete(success: state == .connected)
                break
            }
        }
    }
}

/// Type-erased handle to the in-flight background task, so `@concurrent`
/// tasks can signal completion without capturing the non-Sendable
/// `BGAppRefreshTask` themselves.
///
/// `@unchecked Sendable` with a documented safety invariant: the task object
/// is only ever touched inside a `DispatchWorkItem` enqueued on `queue` —
/// the one queue it is confined to — and `DispatchWorkItem` keeps the hop
/// out of `@Sendable` closure-capture checking. A latch guarantees
/// `setTaskCompleted` runs exactly once. Removal plan: once BackgroundTasks
/// marks `BGTask` `Sendable`, the handle is replaced by a direct capture.
private final class BackgroundTaskHandle: @unchecked Sendable {
    private let queue: DispatchQueue
    private var task: BGAppRefreshTask?
    private var finished = false

    init(queue: DispatchQueue, task: BGAppRefreshTask) {
        self.queue = queue
        self.task = task
    }

    /// Delivers the completion on the handler queue, where the task object
    /// is confined; runs at most once per handle.
    func complete(success: Bool) {
        let item = DispatchWorkItem {
            guard let task = self.task, !self.finished else { return }
            self.finished = true
            self.task = nil
            task.setTaskCompleted(success: success)
        }
        queue.async(execute: item)
    }
}
