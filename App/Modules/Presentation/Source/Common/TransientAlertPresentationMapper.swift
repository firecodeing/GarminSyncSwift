import Domain
import Foundation

/// Presentation mapping of Domain transient alerts to their localized
/// display texts. Presentation is the only localizing layer: Data yields
/// the pure-data ``TransientAlert`` and this mapper produces the strings
/// the alert dialog renders. The dialog keeps the same localized texts as
/// before the A4 restructure ("Sync Error" / "Could not save %@").
enum TransientAlertPresentationMapper {
    static func title(for alert: TransientAlert) -> String {
        switch alert {
        case .persistFailed:
            String(localized: "Sync Error")
        }
    }

    static func message(for alert: TransientAlert) -> String {
        switch alert {
        case .persistFailed(let fileType):
            let format = String(localized: "Could not save %@")
            return String(format: format, fileType.localizedDisplayName)
        }
    }
}
