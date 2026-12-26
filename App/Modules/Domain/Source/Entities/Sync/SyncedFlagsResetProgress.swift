import Foundation

/// Progress of the "Mark All as Not Synced" reset: how many of the listed
/// files the watch has confirmed as marked. `total` grows as the reset's
/// file-list pages arrive; `marked` counts the watch's confirmations.
public struct SyncedFlagsResetProgress: Equatable, Sendable {
    /// True from the moment the reset starts until its last file-list page
    /// has been processed.
    public let inFlight: Bool
    /// Files the watch confirmed as marked not synced.
    public let marked: Int
    /// Files listed for the reset so far.
    public let total: Int

    public init(inFlight: Bool, marked: Int, total: Int) {
        self.inFlight = inFlight
        self.marked = marked
        self.total = total
    }

    /// The resting state before and after a reset.
    public static let idle = SyncedFlagsResetProgress(inFlight: false, marked: 0, total: 0)
}
