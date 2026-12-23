import Foundation

// sourcery: AutoMockable
/// HealthKit export contract. Signatures are already `async`; the protocol
/// is not Main-actor-isolated and inherits `Sendable`.
public protocol HealthKitRepository: Sendable {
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
    func exportSleepSession(_ session: ExportedSleepSession) async throws
    func exportHrvSample(_ sample: ExportedHrvSample) async throws
    func exportWeightSample(_ sample: ExportedWeightSample) async throws
}
