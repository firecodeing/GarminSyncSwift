import Domain
import Foundation
import WidgetKit

/// Why the widget has no readiness to show yet.
enum ReadinessPlaceholder: Equatable, Sendable {
    /// No device row exists in the shared store: no watch is set up and no
    /// data has been saved. The widget directs the user to set up in the app.
    case setupRequired
    /// A device exists but readiness is not computable yet (the baseline is
    /// still collecting). The widget asks the user to sync.
    case collecting
}

/// Timeline entry for the readiness widget: the recomputed Training Readiness
/// Score, or nil when the shared store has no computable readiness. A nil
/// readiness renders the placeholder instead of a number (D2 fresh-store
/// state, A11) — never a "0" score and never a crash (R1.2).
struct ReadinessEntry: TimelineEntry {
    let date: Date
    let readiness: ReadinessScore?
    /// Why no readiness is shown; ignored when `readiness` is present.
    var placeholder: ReadinessPlaceholder = .collecting
}
