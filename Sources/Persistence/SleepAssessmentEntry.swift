#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class SleepAssessmentEntry {
    public var date: Date
    public var overallScore: Int?
    public var deepScore: Int?
    public var lightScore: Int?
    public var remScore: Int?
    public var awakeScore: Int?
    public var durationScore: Int?
    public var qualityScore: Int?
    public var recoveryScore: Int?
    @Relationship
    public var device: Device?

    public init(
        date: Date,
        overallScore: Int? = nil,
        deepScore: Int? = nil,
        lightScore: Int? = nil,
        remScore: Int? = nil,
        awakeScore: Int? = nil,
        durationScore: Int? = nil,
        qualityScore: Int? = nil,
        recoveryScore: Int? = nil,
        device: Device? = nil
    ) {
        self.date = date
        self.overallScore = overallScore
        self.deepScore = deepScore
        self.lightScore = lightScore
        self.remScore = remScore
        self.awakeScore = awakeScore
        self.durationScore = durationScore
        self.qualityScore = qualityScore
        self.recoveryScore = recoveryScore
        self.device = device
    }
}
#endif
