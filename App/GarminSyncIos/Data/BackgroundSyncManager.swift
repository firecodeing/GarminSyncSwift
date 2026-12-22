import BackgroundTasks
import Combine
import Foundation

@MainActor
final class BackgroundSyncManager {
    static let taskIdentifier = "com.garminsync.GarminSyncIos.backgroundSync"

    private let repository: GarminDeviceRepository
    private let store: DeviceRegistrationRepository
    private let scheduler: BackgroundTaskSchedulerProtocol
    private var cancellables: Set<AnyCancellable> = []

    init(
        repository: GarminDeviceRepository,
        store: DeviceRegistrationRepository,
        scheduler: BackgroundTaskSchedulerProtocol = BGTaskSchedulerWrapper()
    ) {
        self.repository = repository
        self.store = store
        self.scheduler = scheduler
        scheduler.register(forTaskWithIdentifier: Self.taskIdentifier, using: nil) { [weak self] task in
            guard let self, let task = task as? BGAppRefreshTask else { return }
            self.handleBackgroundTask(task)
        }
        repository.connectedDevice
            .sink { [weak self] device in
                // Only a real connection updates the persisted identity and
                // the registration flag; disconnects and app launches (the
                // subject's initial nil) must not erase the stored id.
                guard let self, let device else { return }
                self.store.updateLastConnectedDevice(device)
                self.store.markDeviceRegistered()
            }
            .store(in: &cancellables)
    }

    var lastConnectedDeviceId: UUID? {
        get { store.lastConnectedDeviceId }
        set { store.lastConnectedDeviceId = newValue }
    }

    func scheduleBackgroundSync() {
        let request = BGAppRefreshTaskRequest(identifier: Self.taskIdentifier)
        do {
            try scheduler.submit(request)
        } catch {
            print("Failed to schedule background sync: \(error)")
        }
    }

    func cancelBackgroundSync() {
        scheduler.cancel(taskRequestWithIdentifier: Self.taskIdentifier)
    }

    private func handleBackgroundTask(_ task: BGAppRefreshTask) {
        scheduleBackgroundSync()
        guard let deviceId = lastConnectedDeviceId else {
            task.setTaskCompleted(success: true)
            return
        }
        let device = GarminDevice(id: deviceId, name: nil)
        repository.connect(to: device)
        let timeoutTask = Task {
            try? await Task.sleep(nanoseconds: 25_000_000_000)
            task.setTaskCompleted(success: false)
        }
        let cancellable = repository.connectionState
            .first { $0 == .connected || $0 == .disconnected }
            .sink { state in
                timeoutTask.cancel()
                if state == .connected {
                    task.setTaskCompleted(success: true)
                } else {
                    task.setTaskCompleted(success: false)
                }
            }
        cancellables.insert(cancellable)
    }
}
