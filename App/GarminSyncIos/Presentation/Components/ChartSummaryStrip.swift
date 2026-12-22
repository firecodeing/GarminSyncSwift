import SwiftUI

/// Average / minimum / maximum annotation strip shown above a chart for its
/// visible range, formatted with the shared decimal style and the chart's
/// unit. An empty input renders nothing.
struct ChartSummaryStrip: View {
    let values: [Double]
    let unit: String

    var body: some View {
        if values.isEmpty {
            EmptyView()
        } else {
            HStack(spacing: 20) {
                summaryColumn(title: "AVG", value: average)
                summaryColumn(title: "MIN", value: minimum)
                summaryColumn(title: "MAX", value: maximum)
                Spacer(minLength: 0)
            }
        }
    }

    private func summaryColumn(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text("\(value) \(unit)")
                .font(.caption.bold())
        }
    }

    private var average: String {
        guard !values.isEmpty else { return "—" }
        return format(values.reduce(0, +) / Double(values.count))
    }

    private var minimum: String {
        format(values.min() ?? 0)
    }

    private var maximum: String {
        format(values.max() ?? 0)
    }

    private func format(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 1
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}
