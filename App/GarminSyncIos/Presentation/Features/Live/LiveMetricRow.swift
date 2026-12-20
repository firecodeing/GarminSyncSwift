import Foundation

/// One row of the live metrics screen: a title, the latest value text (or a
/// waiting placeholder), and a system image.
struct LiveMetricRow: Equatable {
    let title: String
    let value: String
    let systemImage: String
}
