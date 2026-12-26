public struct PipelineProgress: Equatable, Sendable {
    public let stage: PipelineStage
    public let stageFraction: Double
    public let overallFraction: Double

    public init(stage: PipelineStage, stageFraction: Double, overallFraction: Double) {
        self.stage = stage
        self.stageFraction = stageFraction
        self.overallFraction = overallFraction
    }
}
