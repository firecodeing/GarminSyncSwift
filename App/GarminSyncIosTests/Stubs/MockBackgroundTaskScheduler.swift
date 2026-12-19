import BackgroundTasks
import Foundation
@testable import GarminSyncIos

final class MockBackgroundTaskScheduler: BackgroundTaskSchedulerProtocol {
    var registeredHandlers: [String: (BGTask) -> Void] = [:]
    var submittedRequests: [BGTaskRequest] = []
    var cancelledIdentifiers: [String] = []

    func register(
        forTaskWithIdentifier identifier: String,
        using queue: DispatchQueue?,
        launchHandler handler: @escaping (BGTask) -> Void
    ) {
        registeredHandlers[identifier] = handler
    }

    func submit(_ taskRequest: BGTaskRequest) throws {
        submittedRequests.append(taskRequest)
    }

    func cancel(taskRequestWithIdentifier identifier: String) {
        cancelledIdentifiers.append(identifier)
    }
}
