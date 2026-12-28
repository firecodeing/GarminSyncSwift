import Domain
import SwiftUI

/// Presentation mapping of the domain heart-rate zone classification:
/// the localized zone names and the stress band token colors. The zone
/// classification itself lives in the domain (``HeartRateZone``); this
/// mapper only turns zones and bpm values into what the views render.
enum HeartRateZoneMapper {
    /// The localized zone name of a zone.
    static func localizedName(for zone: HeartRateZone.Zone) -> String {
        switch zone {
        case .low:
            return String(localized: "Low")
        case .moderate:
            return String(localized: "Moderate")
        case .elevated:
            return String(localized: "Elevated")
        case .high:
            return String(localized: "High")
        }
    }

    /// The localized zone name of a bpm value under the given boundaries.
    static func name(forBpm bpm: Double, boundaries: HeartRateZone.Boundaries) -> String {
        localizedName(for: HeartRateZone.Zone.containing(bpm, boundaries: boundaries))
    }

    /// The localized zone name under the design boundaries.
    static func name(forBpm bpm: Double) -> String {
        name(forBpm: bpm, boundaries: .design)
    }

    /// The stroke/annotation color of a bpm value: the stress band token
    /// family (blue, green, yellow, red from low to high) with light/dark
    /// variants — the hues are identical, so no new hexes.
    static func color(forBpm bpm: Double, boundaries: HeartRateZone.Boundaries) -> Color {
        switch HeartRateZone.Zone.containing(bpm, boundaries: boundaries) {
        case .low:
            return VitalPalette.stressBand1
        case .moderate:
            return VitalPalette.stressBand2
        case .elevated:
            return VitalPalette.stressBand3
        case .high:
            return VitalPalette.stressBand4
        }
    }

    /// The stroke/annotation color under the design boundaries.
    static func color(forBpm bpm: Double) -> Color {
        color(forBpm: bpm, boundaries: .design)
    }
}
