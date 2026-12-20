import BackgroundTasks
import Foundation

// sourcery: AutoMockable
@MainActor
protocol BackgroundTaskSchedulerProtocol: AnyObject {
    func register(
        forTaskWithIdentifier identifier: String,
        using queue: DispatchQueue?,
        launchHandler handler: @escaping (BGTask) -> Void
    )
    func submit(_ taskRequest: BGTaskRequest) throws
    func cancel(taskRequestWithIdentifier identifier: String)
}

final class BGTaskSchedulerWrapper: BackgroundTaskSchedulerProtocol {
    private let scheduler: BGTaskScheduler

    init(_ scheduler: BGTaskScheduler = .shared) {
        self.scheduler = scheduler
    }

    func register(
        forTaskWithIdentifier identifier: String,
        using queue: DispatchQueue?,
        launchHandler handler: @escaping (BGTask) -> Void
    ) {
        scheduler.register(forTaskWithIdentifier: identifier, using: queue, launchHandler: handler)
    }

    func submit(_ taskRequest: BGTaskRequest) throws {
        try scheduler.submit(taskRequest)
    }

    func cancel(taskRequestWithIdentifier identifier: String) {
        scheduler.cancel(taskRequestWithIdentifier: identifier)
    }
}
