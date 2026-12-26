import SwiftUI

/// The metric identity of a card, chart or badge. One case per metric,
/// exposing the metric's `VitalPalette` accent (graphics and large
/// text), its small-text-safe variant, and its localized display name.
/// Color carries metric identity — heart red, sleep indigo family, stress
/// orange, battery gold, energy green, HRV deep green-teal, readiness
/// bright teal (no purple anywhere, Q12).
public enum MetricAccent: CaseIterable {
    case heartRate
    case sleep
    case stress
    case bodyBattery
    case activity
    case hrv
    case readiness

    /// The metric accent for graphics and large text.
    public var color: Color {
        switch self {
        case .heartRate:
            return VitalPalette.heart
        case .sleep:
            return VitalPalette.sleepDeep
        case .stress:
            return VitalPalette.stress
        case .bodyBattery:
            return VitalPalette.battery
        case .activity:
            return VitalPalette.energy
        case .hrv:
            return VitalPalette.hrv
        case .readiness:
            return VitalPalette.ready
        }
    }

    /// The small-text-safe variant of the metric accent (WCAG 4.5:1 on
    /// `card` in both appearances, locked by
    /// `VitalPaletteContrastTests`).
    public var textSafeColor: Color {
        switch self {
        case .heartRate:
            return VitalPalette.heartText
        case .sleep:
            // The sleep metric's indigo family: the text-safe indigo
            // token of the Vital palette.
            return VitalPalette.sleepRemText
        case .stress:
            return VitalPalette.stressText
        case .bodyBattery:
            return VitalPalette.batteryText
        case .activity:
            return VitalPalette.energyText
        case .hrv:
            return VitalPalette.hrvText
        case .readiness:
            return VitalPalette.readyText
        }
    }

    /// The localized metric display name.
    public var localizedName: String {
        switch self {
        case .heartRate:
            return String(localized: "Heart Rate")
        case .sleep:
            return String(localized: "Sleep")
        case .stress:
            return String(localized: "Stress")
        case .bodyBattery:
            return String(localized: "Body Battery")
        case .activity:
            return String(localized: "Activity")
        case .hrv:
            return String(localized: "HRV")
        case .readiness:
            return String(localized: "Readiness")
        }
    }
}
