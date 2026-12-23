import SwiftUI

/// Configurable-column grid of metric cells for Field Instrument screens
/// (2 columns by default), with hairline dividers between cells. Each cell
/// shows a quiet label over a numeric value; `LazyVGrid` keeps the column
/// widths of a full row even when the last row is partial.
struct MetricsGrid: View {
    /// One grid cell: a quiet label over a numeric value.
    struct MetricCell: Hashable {
        let label: String
        let value: String

        init(label: String, value: String) {
            self.label = label
            self.value = value
        }
    }

    let columns: Int
    let cells: [MetricCell]

    init(columns: Int = 2, cells: [MetricCell]) {
        self.columns = max(1, columns)
        self.cells = cells
    }

    var body: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: columns),
            spacing: 0
        ) {
            ForEach(cells.indices, id: \.self) { index in
                let cell = cells[index]
                let column = index % columns
                GridCell(
                    cell: cell,
                    showsVerticalDivider: column < columns - 1 && index + 1 < cells.count,
                    showsHorizontalDivider: index + columns < cells.count
                )
            }
        }
    }
}

/// One cell of a `MetricsGrid`: label over value, with optional hairline
/// dividers on its trailing and bottom edges.
private struct GridCell: View {
    let cell: MetricsGrid.MetricCell
    let showsVerticalDivider: Bool
    let showsHorizontalDivider: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing4) {
            Text(cell.label)
                .font(FieldType.label)
                .tracking(FieldType.labelTracking)
                .foregroundStyle(FieldPalette.labelSecondary)
            Text(cell.value)
                .font(FieldType.numeric)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .foregroundStyle(FieldPalette.labelPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(FieldLayout.spacing12)
        .overlay(alignment: .trailing) {
            if showsVerticalDivider {
                Rectangle()
                    .fill(dividerColor)
                    .frame(width: 1)
                    .frame(maxHeight: .infinity)
            }
        }
        .overlay(alignment: .bottom) {
            if showsHorizontalDivider {
                Rectangle()
                    .fill(dividerColor)
                    .frame(height: 1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "\(cell.label), \(cell.value)"))
    }

    private var dividerColor: Color {
        FieldPalette.labelSecondary.opacity(0.2)
    }
}
