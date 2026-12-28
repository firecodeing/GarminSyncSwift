import Foundation

/// The value-zone classification of heart-rate samples: a bpm value maps
/// to one of the four visual bands. Promoted from the presentation chart
/// so the day-curve chart, the heart-rate detail page and the trend
/// rules share one classification. Zone boundaries default to the HTML
/// `zoneFor` design constants (Low below 80, Moderate 80-99, Elevated
/// 100-129, High 130 and above) but are replaced by the user's real
/// watch zones when they have been synced (``Boundaries/fromZones``).
/// Domain returns the zone only — Presentation maps it to colors and
/// localized names.
public enum HeartRateZone {
    /// The four visual heart-rate bands' upper boundaries in bpm plus the
    /// chart's y domain top.
    public struct Boundaries: Equatable, Sendable {
        /// Upper bound of the Low band (exclusive).
        public var lowUpper: Double
        /// Upper bound of the Moderate band.
        public var moderateUpper: Double
        /// Upper bound of the Elevated band.
        public var elevatedUpper: Double
        /// Top of the chart's y domain; at or above `elevatedUpper`.
        public var domainTop: Double

        public init(lowUpper: Double, moderateUpper: Double, elevatedUpper: Double, domainTop: Double) {
            self.lowUpper = lowUpper
            self.moderateUpper = moderateUpper
            self.elevatedUpper = elevatedUpper
            self.domainTop = domainTop
        }

        /// The HTML design constants: Low below 80, Moderate 80-99,
        /// Elevated 100-129, High 130 and above, domain 44-150.
        public static let design = Boundaries(lowUpper: 80, moderateUpper: 100, elevatedUpper: 130, domainTop: 150)

        /// Boundaries derived from the watch's synced zone configuration.
        /// The watch's five zones are merged into the four visual bands
        /// (Z1+Z2 into Low, Z3 into Moderate, Z4 into Elevated, Z5 into
        /// High); when only the maximum heart rate is known the Garmin
        /// default percentages of it are used (60/70/80/90). The domain
        /// always keeps room for the design top so short peaks stay
        /// readable. Returns nil when neither zones nor a maximum heart
        /// rate are synced.
        public static func fromZones(_ zones: HeartRateZones?) -> Boundaries? {
            guard let zones else { return nil }
            if zones.zoneBoundaries.count >= 4 {
                let highs = zones.zoneBoundaries.map(Double.init)
                let domainTop = max(
                    design.domainTop,
                    zones.maxHeartRate.map(Double.init) ?? 0,
                    highs.last ?? 0
                )
                return Boundaries(
                    lowUpper: highs[1],
                    moderateUpper: highs[2],
                    elevatedUpper: highs[3],
                    domainTop: domainTop
                )
            }
            guard let maxHeartRate = zones.maxHeartRate.map(Double.init) else { return nil }
            let domainTop = max(design.domainTop, maxHeartRate, zones.zoneBoundaries.last.map(Double.init) ?? 0)
            return Boundaries(
                lowUpper: (maxHeartRate * 0.60).rounded(),
                moderateUpper: (maxHeartRate * 0.70).rounded(),
                elevatedUpper: (maxHeartRate * 0.80).rounded(),
                domainTop: domainTop
            )
        }
    }

    /// The four heart-rate zones.
    public enum Zone: Equatable, Sendable {
        case low
        case moderate
        case elevated
        case high

        /// The zone containing `bpm` under the given boundaries.
        public static func containing(_ bpm: Double, boundaries: Boundaries) -> Zone {
            switch bpm {
            case ..<boundaries.lowUpper:
                return .low
            case boundaries.lowUpper..<boundaries.moderateUpper:
                return .moderate
            case boundaries.moderateUpper..<boundaries.elevatedUpper:
                return .elevated
            default:
                return .high
            }
        }

        /// The zone containing `bpm` under the design boundaries.
        public static func containing(_ bpm: Double) -> Zone {
            containing(bpm, boundaries: .design)
        }
    }
}
