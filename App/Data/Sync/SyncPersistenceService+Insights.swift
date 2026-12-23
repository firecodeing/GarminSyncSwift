import Domain
import Foundation

import Persistence
import SQLiteData

extension SyncPersistenceService {
    public func sleepSessionTotals(deviceId: String, since: Date) async -> [SleepSessionTotal] {
        fetchRows(SleepSession.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
            .filter { $0.startDate >= since }
            .sorted { $0.startDate < $1.startDate }
            .map { session in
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
        fetchRows(HrvSample.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
            .filter { $0.timestamp >= since && $0.value != nil }
            .sorted { $0.timestamp < $1.timestamp }
            .compactMap { sample in
                guard let value = sample.value else { return nil }
                return HrvPoint(timestamp: sample.timestamp, value: value)
            }
    }
}
