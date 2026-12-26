import FITSwiftSDK
import Foundation
import Testing
@testable import GarminCore

/// Tests for the SETTINGS file parser: the user profile the watch syncs
/// with its settings.
@Suite("FIT settings parser")
struct FitSettingsParserTests {
    @Test
    func parsesUserProfileIntoSettingsData() throws {
        let encoder = Encoder()

        let profile = UserProfileMesg()
        try profile.setGender(.female)
        try profile.setAge(35)
        try profile.setHeight(1.80)
        try profile.setWeight(68)
        try profile.setRestingHeartRate(55)
        try profile.setDefaultMaxHeartRate(190)
        try profile.setDefaultMaxRunningHeartRate(192)
        try profile.setDefaultMaxBikingHeartRate(178)
        encoder.write(mesg: profile)

        let parser = FitSettingsParser()
        try parser.parse([UInt8](encoder.close()))

        let parsed = try #require(parser.profile)
        #expect(parsed.gender == .female)
        #expect(parsed.age == 35)
        #expect(parsed.height == 1.80)
        #expect(parsed.weight == 68)
        #expect(parsed.restingHeartRate == 55)
        #expect(parsed.maxHeartRate == 190)
        #expect(parsed.maxRunningHeartRate == 192)
        #expect(parsed.maxBikingHeartRate == 178)
    }

    /// The registry routes the settings file type to the settings parser.
    @Test
    func registryRoutesSettingsFilesToTheSettingsParser() throws {
        let encoder = Encoder()
        let profile = UserProfileMesg()
        try profile.setAge(42)
        try profile.setDefaultMaxHeartRate(185)
        encoder.write(mesg: profile)

        let result = try FitParserRegistry.parse([UInt8](encoder.close()), fileType: .settings)
        guard case .settings(let data) = result else {
            Issue.record("expected a settings parse result")
            return
        }
        #expect(data.profile?.age == 42)
        #expect(data.profile?.maxHeartRate == 185)
    }
}
