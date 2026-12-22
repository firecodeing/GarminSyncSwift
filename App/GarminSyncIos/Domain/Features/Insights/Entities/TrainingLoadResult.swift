import Foundation

/// Training Load (A1): acute-to-chronic workload ratio. Present whenever
/// computable; the band carries whether it fires.
struct TrainingLoadResult: Equatable, Sendable {
    let acwr: Double
    let acuteLoad: Double
    let chronicLoad: Double
    let band: AcwrBand
}
