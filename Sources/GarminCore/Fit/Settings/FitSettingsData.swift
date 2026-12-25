import Foundation

/// The user-profile part of the parsed SETTINGS FIT file.
public struct FitSettingsData: Equatable, Sendable {
    public let profile: FitUserProfileSample?

    public init(profile: FitUserProfileSample?) {
        self.profile = profile
    }
}
