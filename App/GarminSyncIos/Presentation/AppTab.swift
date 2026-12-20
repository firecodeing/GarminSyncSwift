import SwiftUI

enum AppTab: String, Hashable, Identifiable {
    case dashboard
    case scan

    var id: String { rawValue }
}
