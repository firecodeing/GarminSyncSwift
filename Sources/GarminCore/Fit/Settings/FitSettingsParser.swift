import FITSwiftSDK
import Foundation
import GarminEntities

/// Parses the SETTINGS FIT file the watch uploads when the user changes
/// device settings, extracting the user-profile message: the physical
/// characteristics and heart-rate limits otherwise unavailable to the app.
public final class FitSettingsParser {
    public private(set) var profile: FitUserProfileSample?

    public var data: FitSettingsData {
        FitSettingsData(profile: profile)
    }

    public init() {}

    public func parse(_ data: [UInt8]) throws {
        let decoder = Decoder(stream: InputStream(data: Data(data)))
        let broadcaster = MesgBroadcaster()
        decoder.addMesgListener(broadcaster)
        broadcaster.addListener(self as UserProfileMesgListener)
        try decoder.read()
    }

    private func handleUserProfile(_ mesg: UserProfileMesg) {
        // The user-profile message carries no timestamp of its own; the
        // profile is the watch's current state, replaced wholesale on every
        // settings sync, so no date is recorded.
        profile = FitUserProfileSample(
            date: nil,
            gender: FitEnumMapping.map(mesg.getGender()),
            age: mesg.getAge(),
            height: mesg.getHeight(),
            weight: mesg.getWeight(),
            restingHeartRate: mesg.getRestingHeartRate(),
            maxHeartRate: mesg.getDefaultMaxHeartRate(),
            maxRunningHeartRate: mesg.getDefaultMaxRunningHeartRate(),
            maxBikingHeartRate: mesg.getDefaultMaxBikingHeartRate()
        )
    }
}

extension FitSettingsParser: UserProfileMesgListener {
    public func onMesg(_ mesg: UserProfileMesg) {
        handleUserProfile(mesg)
    }
}
