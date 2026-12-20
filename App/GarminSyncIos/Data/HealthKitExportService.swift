import Foundation

#if canImport(HealthKit) && os(iOS)
import GarminCore
import HealthKit
import HealthKitExport

@available(iOS 17, *)
final class HealthKitExportService: HealthKitRepository, Sendable {
    private let exporter: HealthKitExporter

    init(exporter: HealthKitExporter = HealthKitExporter()) {
        self.exporter = exporter
    }

    func requestAuthorization() async throws {
        try await exporter.requestAuthorization()
    }

    func exportWorkout(title: String, sport: String?, startDate: Date, endDate: Date?) async throws {
        try await exporter.exportWorkout(title: title, sport: sport, startDate: startDate, endDate: endDate)
    }

    func exportActivitySample(
        timestamp: Date,
        heartRate: Int?,
        calories: Double?,
        steps: Int?,
        distance: Double?,
        activeTime: Double?
    ) async throws {
        try await exporter.exportActivitySample(
            timestamp: timestamp,
            heartRate: heartRate,
            calories: calories,
            steps: steps,
            distance: distance,
            activeTime: activeTime
        )
    }

    func exportSleepSession(
        startDate: Date,
        deepDuration: TimeInterval,
        lightDuration: TimeInterval,
        remDuration: TimeInterval,
        awakeDuration: TimeInterval
    ) async throws {
        try await exporter.exportSleepSession(
            startDate: startDate,
            deepDuration: deepDuration,
            lightDuration: lightDuration,
            remDuration: remDuration,
            awakeDuration: awakeDuration
        )
    }

    func exportSleepSession(_ session: FitSleepSession) async throws {
        try await exporter.exportSleepSession(session)
    }

    func exportHrvSample(_ sample: FitHrvSample) async throws {
        try await exporter.exportHrvSample(sample)
    }

    func exportWeightSample(_ sample: FitWeightSample) async throws {
        try await exporter.exportWeightSample(sample)
    }
}
#endif
