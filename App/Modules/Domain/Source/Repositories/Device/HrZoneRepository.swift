import Foundation

// sourcery: AutoMockable
public protocol HrZoneRepository: Sendable {
    /// The most recent heart-rate zone configuration synced for the device.
    func latestHrZones(deviceId: String) async -> HeartRateZones?
}
