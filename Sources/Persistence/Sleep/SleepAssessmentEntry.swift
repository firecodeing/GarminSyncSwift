import Foundation
import SQLiteData

@Table("sleep_assessment_entries")
public struct SleepAssessmentEntry: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var date: Date
    public var overallScore: Int?
    public var deepScore: Int?
    public var lightScore: Int?
    public var remScore: Int?
    public var awakeScore: Int?
    public var durationScore: Int?
    public var qualityScore: Int?
    public var recoveryScore: Int?
    public var deviceID: Device.ID?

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
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.date = date
        self.overallScore = overallScore
        self.deepScore = deepScore
        self.lightScore = lightScore
        self.remScore = remScore
        self.awakeScore = awakeScore
        self.durationScore = durationScore
        self.qualityScore = qualityScore
        self.recoveryScore = recoveryScore
        self.deviceID = deviceID
    }
}
