import Foundation

#if canImport(SwiftData)
import GarminCore
import Persistence
import SwiftData

@available(iOS 17, *)
@MainActor
final class SyncPersistenceService {
    private let modelContainer: ModelContainer
    private let modelContext: ModelContext
    private let healthKitRepository: (any HealthKitRepository)?

    init(healthKitRepository: (any HealthKitRepository)? = nil) {
        do {
            let configuration = ModelConfiguration()
            modelContainer = try ModelContainer(
                for: Device.self, ActivitySample.self, Workout.self, SleepSession.self, PaiScore.self,
                configurations: configuration
            )
            modelContext = ModelContext(modelContainer)
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }
        self.healthKitRepository = healthKitRepository
    }

    /// Persist monitoring samples from a FIT file and export them to HealthKit.
    func persistAndExport(monitoringSamples: [FitMonitoringSample], deviceId: String, deviceName: String) async {
        guard let device = findOrCreateDevice(deviceId: deviceId, deviceName: deviceName) else { return }
        for sample in monitoringSamples {
            guard let date = sample.date else { continue }
            let heartRate = sample.heartRate.map { Int($0) }
            let calories = sample.calories.map { Double($0) }
            let steps = sample.steps.map { Int($0) }
            let distance = sample.distance
            let activeTime = sample.activeTime
            let activitySample = ActivitySample(
                timestamp: date,
                heartRate: heartRate,
                calories: calories,
                steps: steps,
                distance: distance,
                activeTime: activeTime,
                device: device
            )
            modelContext.insert(activitySample)
            if let healthKit = healthKitRepository {
                do {
                    try await healthKit.exportActivitySample(
                        timestamp: date,
                        heartRate: heartRate,
                        calories: calories,
                        steps: steps,
                        distance: distance,
                        activeTime: activeTime
                    )
                } catch {
                    print("HealthKit export failed: \(error)")
                }
            }
        }
        try? modelContext.save()
    }

    private func findOrCreateDevice(deviceId: String, deviceName: String) -> Device? {
        let descriptor = FetchDescriptor<Device>()
        guard let device = try? modelContext.fetch(descriptor).first(where: { $0.deviceId == deviceId }) else {
            let newDevice = Device(deviceId: deviceId, name: deviceName)
            modelContext.insert(newDevice)
            return newDevice
        }
        return device
    }
}
#endif
