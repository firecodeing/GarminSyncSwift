import SwiftUI

enum AppTab: String, Hashable, Identifiable {
    case dashboard
    case scan
    case settings

    var id: String { rawValue }

    static func visibleTabs(isDeviceRegistered: Bool) -> [AppTab] {
        if isDeviceRegistered {
            return [.dashboard, .settings]
        }
        return [.dashboard, .scan, .settings]
    }
}
