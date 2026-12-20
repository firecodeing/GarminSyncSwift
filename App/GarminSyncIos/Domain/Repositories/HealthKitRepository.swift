import Foundation
import GarminCore

// sourcery: AutoMockable
@MainActor
protocol HealthKitRepository: Sendable {
    func requestAuthorization() async throws
    func exportWorkout(title: String, sport: String?, startDate: Date, endDate: Date?) async throws
    func exportActivitySample(
        timestamp: Date,
        heartRate: Int?,
        calories: Double?,
        steps: Int?,
        distance: Double?,
        activeTime: Double?
    ) async throws
    func exportSleepSession(
        startDate: Date,
        deepDuration: TimeInterval,
        lightDuration: TimeInterval,
        remDuration: TimeInterval,
        awakeDuration: TimeInterval
    ) async throws
    func exportSleepSession(_ session: FitSleepSession) async throws
    func exportHrvSample(_ sample: FitHrvSample) async throws
    func exportWeightSample(_ sample: FitWeightSample) async throws
}
