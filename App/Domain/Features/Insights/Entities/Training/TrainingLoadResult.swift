import Foundation

/// Training Load (A1): acute-to-chronic workload ratio. Present whenever
/// computable; the band carries whether it fires.
public struct TrainingLoadResult: Equatable, Sendable {
    public let acwr: Double
    public let acuteLoad: Double
    public let chronicLoad: Double
    public let band: AcwrBand
}
