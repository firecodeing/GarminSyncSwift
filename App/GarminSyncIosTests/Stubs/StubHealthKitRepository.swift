import Foundation
@testable import GarminSyncIos

final class StubHealthKitRepository: HealthKitRepository, @unchecked Sendable {
    var requestAuthorizationCallCount = 0
    var exportWorkoutCallCount = 0
    var exportActivitySampleCallCount = 0
    var exportSleepSessionCallCount = 0
    var exportHrvSampleCallCount = 0
    var exportWeightSampleCallCount = 0
    var shouldThrowError = false

    func requestAuthorization() async throws {
        requestAuthorizationCallCount += 1
        if shouldThrowError {
            throw StubError.testError
        }
    }

    func exportWorkout(title: String, sport: String?, startDate: Date, endDate: Date?) async throws {
        exportWorkoutCallCount += 1
        if shouldThrowError {
            throw StubError.testError
        }
    }

    func exportActivitySample(
        timestamp: Date,
        heartRate: Int?,
        calories: Double?,
        steps: Int?,
        distance: Double?,
        activeTime: Double?
    ) async throws {
        exportActivitySampleCallCount += 1
        if shouldThrowError {
            throw StubError.testError
        }
    }

    func exportSleepSession(
        startDate: Date,
        deepDuration: TimeInterval,
        lightDuration: TimeInterval,
        remDuration: TimeInterval,
        awakeDuration: TimeInterval
    ) async throws {
        exportSleepSessionCallCount += 1
        if shouldThrowError {
            throw StubError.testError
        }
    }

    func exportSleepSession(_ session: ExportedSleepSession) async throws {
        exportSleepSessionCallCount += 1
        if shouldThrowError {
            throw StubError.testError
        }
    }

    func exportHrvSample(_ sample: ExportedHrvSample) async throws {
        exportHrvSampleCallCount += 1
        if shouldThrowError {
            throw StubError.testError
        }
    }

    func exportWeightSample(_ sample: ExportedWeightSample) async throws {
        exportWeightSampleCallCount += 1
        if shouldThrowError {
            throw StubError.testError
        }
    }
}

enum StubError: Error {
    case testError
}
