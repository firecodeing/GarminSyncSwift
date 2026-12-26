import BackgroundTasks
import Foundation

// sourcery: AutoMockable
/// Background task scheduler contract. Not Main-actor-isolated: `BGTaskScheduler`
/// is thread-safe, and the wrapper is used from the background-sync handler
/// queue and from the Main actor alike.
public protocol BackgroundTaskSchedulerProtocol: AnyObject {
    func register(
        forTaskWithIdentifier identifier: String,
        using queue: DispatchQueue?,
        launchHandler handler: @escaping (BGTask) -> Void
    )
    func submit(_ taskRequest: BGTaskRequest) throws
    func cancel(taskRequestWithIdentifier identifier: String)
}

public final class BGTaskSchedulerWrapper: BackgroundTaskSchedulerProtocol {
    private let scheduler: BGTaskScheduler

    public init(_ scheduler: BGTaskScheduler = .shared) {
        self.scheduler = scheduler
    }

    public func register(
        forTaskWithIdentifier identifier: String,
        using queue: DispatchQueue?,
        launchHandler handler: @escaping (BGTask) -> Void
    ) {
        scheduler.register(forTaskWithIdentifier: identifier, using: queue, launchHandler: handler)
    }

    public func submit(_ taskRequest: BGTaskRequest) throws {
        try scheduler.submit(taskRequest)
    }

    public func cancel(taskRequestWithIdentifier identifier: String) {
        scheduler.cancel(taskRequestWithIdentifier: identifier)
    }
}
