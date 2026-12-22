import Foundation

enum AppTab: String, CaseIterable, Hashable, Identifiable {
    case summary
    case insights
    case settings

    var id: String { rawValue }
}
