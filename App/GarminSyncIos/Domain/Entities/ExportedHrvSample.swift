import Foundation

struct ExportedHrvSample: Equatable, Sendable {
    let timestamp: Date?
    let value: Double?

    init(timestamp: Date?, value: Double?) {
        self.timestamp = timestamp
        self.value = value
    }
}
