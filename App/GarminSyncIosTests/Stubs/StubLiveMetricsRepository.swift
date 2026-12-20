import Combine
import Foundation
@testable import GarminSyncIos

@MainActor
final class StubLiveMetricsRepository: LiveMetricsRepository {
    let snapshotSubject = CurrentValueSubject<LiveMetricsSnapshot?, Never>(nil)
    let isActiveSubject = CurrentValueSubject<Bool, Never>(false)
    var startCallCount = 0
    var stopCallCount = 0

    var snapshot: AnyPublisher<LiveMetricsSnapshot?, Never> {
        snapshotSubject.eraseToAnyPublisher()
    }

    var isActive: AnyPublisher<Bool, Never> {
        isActiveSubject.eraseToAnyPublisher()
    }

    func start() {
        startCallCount += 1
    }

    func stop() {
        stopCallCount += 1
    }
}
