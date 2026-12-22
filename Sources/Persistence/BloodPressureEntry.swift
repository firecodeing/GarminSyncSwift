#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class BloodPressureEntry {
    public var date: Date
    public var systolic: Int?
    public var diastolic: Int?
    public var meanArterialPressure: Int?
    public var heartRate: Int?
    @Relationship
    public var device: Device?

    public init(
        date: Date,
        systolic: Int? = nil,
        diastolic: Int? = nil,
        meanArterialPressure: Int? = nil,
        heartRate: Int? = nil,
        device: Device? = nil
    ) {
        self.date = date
        self.systolic = systolic
        self.diastolic = diastolic
        self.meanArterialPressure = meanArterialPressure
        self.heartRate = heartRate
        self.device = device
    }
}
#endif
