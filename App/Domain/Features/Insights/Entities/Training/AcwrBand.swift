import Foundation

/// ACWR band of the training-load insight.
public enum AcwrBand: Equatable, Sendable {
    /// ACWR above 1.5 — workload spiking above the chronic baseline.
    case high
    /// ACWR below 0.7 — workload dropping far below the chronic baseline.
    case low
    /// ACWR within 0.8–1.3.
    case sustainable
    /// Any other ACWR.
    case intermediate
}
