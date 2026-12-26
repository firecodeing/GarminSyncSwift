import SwiftUI

/// The three-cell stat row of the detail pages: a hairline top border,
/// then three cells of a small label, an 18 pt bold tabular value and
/// an optional unit. Labels and units render in the HTML 11 pt
/// semibold `ink3` style (`.stat-cell .s-label`/`.s-unit`). Missing
/// data is passed by the caller as an em dash — no value is fabricated
/// here.
struct StatRow: View {
    /// One stat cell: label, value and optional unit.
    struct Cell: Identifiable, Equatable {
        let label: String
        let value: String
        var unit: String? = nil

        var id: String { label }
    }

    let cells: [Cell]

    init(_ cells: Cell...) {
        self.cells = cells
    }

    var body: some View {
        VStack(spacing: 12) {
            Rectangle()
                .fill(VitalPalette.hairline)
                .frame(height: 1)
            HStack(alignment: .top, spacing: 8) {
                ForEach(cells) { cell in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(cell.label)
                            .font(VitalType.statLabel)
                            .foregroundStyle(VitalPalette.ink3)
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(cell.value)
                                .font(VitalType.statValue.monospacedDigit())
                                .foregroundStyle(VitalPalette.ink)
                            if let unit = cell.unit {
                                Text(unit)
                                    .font(VitalType.statLabel.monospacedDigit())
                                    .foregroundStyle(VitalPalette.ink3)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}
