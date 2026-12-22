import Foundation

/// A transient, non-latching user-visible alert. Unlike a pipeline failure
/// it does not latch the sync state: it is presented once and dismissed.
struct TransientAlert: Equatable, Sendable {
    let title: String
    let message: String
}
