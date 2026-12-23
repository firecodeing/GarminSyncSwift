import Foundation

/// A transient, non-latching user-visible alert. Unlike a pipeline failure
/// it does not latch the sync state: it is presented once and dismissed.
///
/// Pure data only: the alert carries Domain values, never localized
/// strings. Presentation maps each case to its localized title + message
/// (``TransientAlertPresentationMapper``), the only localizing layer.
public enum TransientAlert: Equatable, Sendable {
    /// FLAG-9: the persist section of a downloaded file failed; the item
    /// stays unsynced and is pulled again on the next sync.
    case persistFailed(fileType: GarminSyncFileType)
}
