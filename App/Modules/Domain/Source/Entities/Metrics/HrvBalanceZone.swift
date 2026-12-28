import Foundation

/// The zone of a value relative to the persisted HRV baseline: below
/// (red), within (green) or above (yellow). Promoted from the
/// presentation gauge so the dashboard cards and the HRV detail screen
/// share one classification; Presentation maps the zone to its colors
/// and localized strings.
public enum HrvBalanceZone: Equatable, Sendable {
    case below
    case balanced
    case above

    /// The zone containing `value` relative to the balanced range.
    public static func containing(_ value: Double, baseline: (lower: Double, upper: Double)) -> HrvBalanceZone {
        if value < baseline.lower {
            return .below
        }
        if value > baseline.upper {
            return .above
        }
        return .balanced
    }
}
