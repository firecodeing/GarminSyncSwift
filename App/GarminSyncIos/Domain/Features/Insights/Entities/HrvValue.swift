import Foundation

/// One nocturnal HRV value of a chart series.
struct HrvValue: Equatable {
    let timestamp: Date
    let value: Double
}
