import Domain
import Foundation

import Persistence
import SQLiteData

extension SyncPersistenceService {
    public func sleepSessionTotals(deviceId: String, since: Date) async -> [SleepSessionTotal] {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return [] }
        return fetchRows(
            SleepSession.where { $0.deviceID.eq(uuid) && $0.startDate >= since }
                .order { $0.startDate.asc() }
        ).map { session in
            SleepSessionTotal(
                startDate: session.startDate,
                endDate: session.endDate,
                deepMinutes: session.deepDuration / 60,
                lightMinutes: session.lightDuration / 60,
                remMinutes: session.remDuration / 60,
                awakeMinutes: session.awakeDuration / 60,
                overallScore: session.overallScore
            )
        }
    }

    public func hrvPoints(deviceId: String, since: Date) async -> [HrvPoint] {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return [] }
        return fetchRows(
            HrvSample.where { $0.deviceID.eq(uuid) && $0.timestamp >= since }
                .order { $0.timestamp.asc() }
        ).map { sample in
            HrvPoint(timestamp: sample.timestamp, value: sample.value)
        }
    }

    public func hrvSummaryEntries(deviceId: String, since: Date) async -> [HrvSummaryPoint] {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return [] }
        return fetchRows(
            HrvSummaryEntry.where { $0.deviceID.eq(uuid) && $0.date >= since }
                .order { $0.date.asc() }
        ).map { entry in
            HrvSummaryPoint(date: entry.date, lastNightAverage: entry.lastNightAverage)
        }
    }
}
