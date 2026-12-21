import Combine
import Foundation
@testable import GarminSyncIos

@MainActor
final class StubSyncPipeline: SyncPipelineUseCaseProtocol {
    var executeCallCount = 0

    let progressSubject = PassthroughSubject<PipelineProgress, Never>()

    var progress: AnyPublisher<PipelineProgress, Never> {
        progressSubject.eraseToAnyPublisher()
    }

    func execute() {
        executeCallCount += 1
    }
}
