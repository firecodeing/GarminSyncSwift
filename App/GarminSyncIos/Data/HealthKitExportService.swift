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

    func exportSleepSession(_ session: ExportedSleepSession) async throws {
        try await exporter.exportSleepSession(fitSleepSession(from: session))
    }

    func exportHrvSample(_ sample: ExportedHrvSample) async throws {
        try await exporter.exportHrvSample(fitHrvSample(from: sample))
    }

    func exportWeightSample(_ sample: ExportedWeightSample) async throws {
        try await exporter.exportWeightSample(fitWeightSample(from: sample))
    }

    // MARK: - Domain to FIT mapping

    /// Converts a domain sleep session back into the FIT model required by
    /// `HealthKitExporter`, preserving every field losslessly.
    private func fitSleepSession(from session: ExportedSleepSession) -> FitSleepSession {
        FitSleepSession(
            inBedStartDate: session.inBedStartDate,
            inBedEndDate: session.inBedEndDate,
            events: session.events.map { event in
                FitSleepEvent(
                    startDate: event.startDate,
                    endDate: event.endDate,
                    stage: fitSleepStage(from: event.stage)
                )
            }
        )
    }

    private func fitSleepStage(from stage: ExportedSleepStage) -> SleepStage {
        switch stage {
        case .awake:
            return .awake
        case .light:
            return .light
        case .deep:
            return .deep
        case .rem:
            return .rem
        }
    }

    private func fitHrvSample(from sample: ExportedHrvSample) -> FitHrvSample {
        FitHrvSample(timestamp: sample.timestamp, value: sample.value)
    }

    private func fitWeightSample(from sample: ExportedWeightSample) -> FitWeightSample {
        FitWeightSample(
            date: sample.date,
            weight: sample.weight,
            percentFat: sample.percentFat,
            bmi: sample.bmi,
            muscleMass: sample.muscleMass,
            boneMass: sample.boneMass
        )
    }
}
#endif
