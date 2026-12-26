import Foundation

/// A metric that can appear on the live metrics screen. The watch may reject
/// a metric's realtime service at registration; an unsupported metric is
/// hidden from the screen instead of showing a waiting placeholder forever.
public enum LiveMetric: Hashable, Sendable {
    case heartRate
    case steps
    case calories
    case floors
    case bodyBattery
}
