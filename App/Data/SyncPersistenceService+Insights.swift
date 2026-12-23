import Domain
import Foundation

#if canImport(SwiftData)
import Persistence
import SwiftData

extension SyncPersistenceService {
    public func sleepSessionTotals(deviceId: String, since: Date) async -> [SleepSessionTotal] {
        guard let sessions = try? modelContext.fetch(FetchDescriptor<SleepSession>()) else { return [] }
        return sessions
            .filter { $0.device?.deviceId == deviceId && $0.startDate >= since }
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
        guard let samples = try? modelContext.fetch(FetchDescriptor<HrvSample>()) else { return [] }
        return samples
            .filter { $0.device?.deviceId == deviceId && $0.timestamp >= since && $0.value != nil }
            .sorted { $0.timestamp < $1.timestamp }
            .compactMap { sample in
                guard let value = sample.value else { return nil }
                return HrvPoint(timestamp: sample.timestamp, value: value)
            }
    }
}
#endif
