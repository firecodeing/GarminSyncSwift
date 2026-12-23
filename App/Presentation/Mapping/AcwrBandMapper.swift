import Domain
import Foundation

/// Maps an ACWR band to its display label.
enum AcwrBandMapper {
    static func label(for band: AcwrBand) -> String {
        switch band {
        case .high:
            return String(localized: "High")
        case .low:
            return String(localized: "Low")
        case .sustainable:
            return String(localized: "Sustainable")
        case .intermediate:
            return String(localized: "Intermediate")
        }
    }
}
