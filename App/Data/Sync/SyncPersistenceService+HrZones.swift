import Domain
import Foundation
import Persistence

/// Watch heart-rate zone configuration queries. The table holds a single
/// row per device (replaced wholesale on every activity import), so the
/// latest configuration is the device's row.
extension SyncPersistenceService: HrZoneRepository {
    public func latestHrZones(deviceId: String) async -> HeartRateZones? {
        guard
            let entry = fetchRows(HrZoneConfigEntry.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
                .first else { return nil }
        return HeartRateZones(
            maxHeartRate: entry.maxHeartRate,
            thresholdHeartRate: entry.thresholdHeartRate,
            zoneBoundaries: entry.boundaries
        )
    }
}
