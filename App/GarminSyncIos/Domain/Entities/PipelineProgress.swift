struct PipelineProgress: Equatable, Sendable {
    let stage: PipelineStage
    let stageFraction: Double
    let overallFraction: Double
}
