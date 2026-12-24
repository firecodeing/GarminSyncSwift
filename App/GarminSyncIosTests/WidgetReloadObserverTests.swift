import Domain
import Synchronization
import Testing
@testable import GarminSyncIos

/// R3.4: a completed sync triggers a widget timeline reload — the observer
/// calls the injected reloader when the pipeline returns to idle after
/// activity without failure.
struct WidgetReloadObserverTests {
    /// Reloader spy counting reload calls across threads.
    private final class ReloadSpy: @unchecked Sendable {
        private let mutex = Mutex(0)

        func reload() {
            mutex.withLock { $0 += 1 }
        }

        var count: Int {
            mutex.withLock { $0 }
        }
    }

    private func progress(_ stage: PipelineStage) -> PipelineProgress {
        PipelineProgress(stage: stage, stageFraction: 0, overallFraction: 0)
    }

    @Test
    func reloadsWhenPipelineReturnsToIdleAfterActivity() async {
        let source = TestStreamSource<PipelineProgress>()
        let spy = ReloadSpy()
        WidgetReloadObserver(reloader: { spy.reload() }).observe(progress: source.stream)
        #expect(await source.waitForSubscription())

        source.yield(progress(.requestingFiles))
        source.yield(progress(.downloadingFiles(total: 3, current: nil, completed: 1)))
        source.yield(progress(.completed))
        source.yield(progress(.idle))

        #expect(await waitUntil { spy.count == 1 })
    }

    @Test
    func doesNotReloadOnIdleWithoutActivity() async {
        let source = TestStreamSource<PipelineProgress>()
        let spy = ReloadSpy()
        WidgetReloadObserver(reloader: { spy.reload() }).observe(progress: source.stream)
        #expect(await source.waitForSubscription())

        source.yield(progress(.idle))

        try? await Task.sleep(for: .milliseconds(200))
        #expect(spy.count == 0)
    }

    @Test
    func doesNotReloadAfterFailedSession() async {
        let source = TestStreamSource<PipelineProgress>()
        let spy = ReloadSpy()
        WidgetReloadObserver(reloader: { spy.reload() }).observe(progress: source.stream)
        #expect(await source.waitForSubscription())

        source.yield(progress(.requestingFiles))
        source.yield(progress(.failed(.encodingFailed)))
        source.yield(progress(.idle))

        try? await Task.sleep(for: .milliseconds(200))
        #expect(spy.count == 0)
    }
}
