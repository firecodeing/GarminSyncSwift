import Foundation
import SQLiteData

/// `[start, end)` spent at a stage of an estimated night (Q8). Owned child of
/// `EstimatedSleepSession`: the foreign key deletes with the session
/// (ON DELETE CASCADE), the deliberate exception to the SET NULL convention.
/// Mirrors GarminEntities `FitEstimatedSleepStageSpan`, which has no raw
/// values — the persistence enum defines them.
@Table("estimated_sleep_stage_spans")
public struct EstimatedSleepStageSpan: Equatable, Identifiable, Sendable {
    /// A stage the sleep estimator assigns to a minute span.
    public enum Stage: Int, Sendable {
        case awake = 0
        case light = 1
        case deep = 2
        case rem = 3
        /// A not-worn gap inside the night.
        case unknown = 4
    }

    public let id: UUID
    public var sessionID: EstimatedSleepSession.ID
    public var startDate: Date
    public var endDate: Date
    public var stage: Stage

    public init(sessionID: EstimatedSleepSession.ID, startDate: Date, endDate: Date, stage: Stage) {
        id = UUID()
        self.sessionID = sessionID
        self.startDate = startDate
        self.endDate = endDate
        self.stage = stage
    }
}

extension EstimatedSleepStageSpan.Stage: QueryBindable {}
