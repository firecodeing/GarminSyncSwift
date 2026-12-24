import SwiftUI

/// One row of the live metrics screen: a title, the latest value text (or a
/// waiting placeholder), a system image, and an accent tint for the row
/// icon taken from `FieldPalette`.
struct LiveMetricRow: Equatable {
    let title: String
    let value: String
    let systemImage: String
    let tint: Color

    init(title: String, value: String, systemImage: String, tint: Color = FieldPalette.garminBlue) {
        self.title = title
        self.value = value
        self.systemImage = systemImage
        self.tint = tint
    }
}
