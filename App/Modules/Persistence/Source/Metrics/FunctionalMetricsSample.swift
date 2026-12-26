import Foundation
import SQLiteData

/// One functional-metrics record: lactate thresholds and threshold power for
/// cycling and running (Q8). Mirrors GarminEntities
/// `FitFunctionalMetricsSample`.
@Table("functional_metrics_samples")
public struct FunctionalMetricsSample: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    public var cyclingLactateThresholdHr: Int?
    public var functionalThresholdPower: Int?
    public var runningLactateThresholdHr: Int?
    public var runningThresholdPower: Int?
    public var deviceID: Device.ID?

    public init(
        timestamp: Date,
        cyclingLactateThresholdHr: Int? = nil,
        functionalThresholdPower: Int? = nil,
        runningLactateThresholdHr: Int? = nil,
        runningThresholdPower: Int? = nil,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.timestamp = timestamp
        self.cyclingLactateThresholdHr = cyclingLactateThresholdHr
        self.functionalThresholdPower = functionalThresholdPower
        self.runningLactateThresholdHr = runningLactateThresholdHr
        self.runningThresholdPower = runningThresholdPower
        self.deviceID = deviceID
    }
}
