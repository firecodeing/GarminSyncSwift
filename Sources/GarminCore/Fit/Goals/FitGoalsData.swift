import Foundation

/// The parsed content of a GOALS FIT file.
public struct FitGoalsData: Equatable, Sendable {
    public let samples: [FitGoalSample]

    public init(samples: [FitGoalSample]) {
        self.samples = samples
    }
}
