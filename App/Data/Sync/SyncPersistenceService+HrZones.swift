import Domain
import Foundation
import Persistence
import SQLiteData

/// Watch heart-rate zone configuration queries. The table holds a single
/// row per device (replaced wholesale on every activity import), so the
/// latest configuration is the device's row.
extension SyncPersistenceService: HrZoneRepository {
    public func latestHrZones(deviceId: String) async -> HeartRateZones? {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return nil }
        guard
            let entry = fetchRows(
                HrZoneConfigEntry.where { $0.deviceID.eq(uuid) }.limit(1)
            ).first else { return nil }
        return HeartRateZones(
            maxHeartRate: entry.maxHeartRate,
            thresholdHeartRate: entry.thresholdHeartRate,
            zoneBoundaries: entry.boundaries
        )
    }
}
