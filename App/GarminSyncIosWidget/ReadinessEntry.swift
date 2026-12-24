import Domain
import Foundation
import WidgetKit

/// Timeline entry for the readiness widget: the recomputed Training Readiness
/// Score, or nil when the shared store has no computable readiness. A nil
/// readiness renders the placeholder instead of a number (D2 fresh-store
/// state, A11) — never a "0" score and never a crash (R1.2).
struct ReadinessEntry: TimelineEntry {
    let date: Date
    let readiness: ReadinessScore?
}
