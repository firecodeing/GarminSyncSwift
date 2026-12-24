import Domain
import Foundation
import WidgetKit

/// Reloads the home-screen widget when a sync completes (A8): subscribes to
/// the sync pipeline's progress stream and calls the injected reloader when
/// the pipeline returns to idle after activity without failure, so the widget
/// reflects new data without waiting for the next scheduled refresh (R3.4).
///
/// The reloader is injected for testability; production passes
/// `WidgetCenter.shared.reloadAllTimelines`.
final class WidgetReloadObserver {
    private let reloader: @Sendable () -> Void

    init(reloader: @escaping @Sendable () -> Void = { WidgetCenter.shared.reloadAllTimelines() }) {
        self.reloader = reloader
    }

    /// Long-lived stream subscription (a justified task: a long-lived stream
    /// subscription). The task captures only the injected reloader and the
    /// stream, so the observer itself needs no retention beyond this call.
    func observe(progress: AsyncStream<PipelineProgress>) {
        let reload = reloader
        Task { @concurrent in
            var sawActivity = false
            for await value in progress {
                switch value.stage {
                case .idle:
                    if sawActivity {
                        sawActivity = false
                        reload()
                    }
                case .failed:
                    // A failed session does not reload: the session ended
                    // without completing, and the failure is surfaced in-app.
                    sawActivity = false
                default:
                    sawActivity = true
                }
            }
        }
    }
}
