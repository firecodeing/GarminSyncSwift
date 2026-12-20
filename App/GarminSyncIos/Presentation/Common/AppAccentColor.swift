import SwiftUI

/// App-wide accent color choices, persisted via the "accentColorPreference"
/// UserDefaults key. The string raw values make the enum @AppStorage-compatible.
public enum AppAccentColor: String, CaseIterable, Hashable {
    case systemBlue
    case garminBlue
    case purple
    case pink
    case orange
    case green

    /// The color applied app-wide as the tint. systemBlue maps to the iOS
    /// system blue that matches the default tint in light and dark appearance;
    /// garminBlue maps to the Garmin brand blue #007CC3.
    public var color: Color {
        switch self {
        case .systemBlue:
            return Color(uiColor: .systemBlue)
        case .garminBlue:
            return Color(red: 0, green: 124.0 / 255.0, blue: 195.0 / 255.0)
        case .purple:
            return .purple
        case .pink:
            return .pink
        case .orange:
            return .orange
        case .green:
            return .green
        }
    }

    /// Localized display name shown in the appearance picker.
    public var displayName: String {
        switch self {
        case .systemBlue:
            return String(localized: "System Blue")
        case .garminBlue:
            return String(localized: "Garmin Blue")
        case .purple:
            return String(localized: "Purple")
        case .pink:
            return String(localized: "Pink")
        case .orange:
            return String(localized: "Orange")
        case .green:
            return String(localized: "Green")
        }
    }
}
