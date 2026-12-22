import Charts
import SwiftUI

/// Line chart with tap/scrub inspection over generic date/value points: a
/// tap or drag on the chart area is mapped through the chart proxy to the
/// nearest sample, a marker line and point follow the touch, and a label
/// shows the exact date and value. The selection is held in state, so the
/// indicator and label persist after the finger lifts.
struct InspectableLineChart: View {
    /// One chart point; `id` is the date so the chart can identify points.
    struct LinePoint: Identifiable {
        let date: Date
        let value: Double

        var id: Date { date }
    }

    let points: [LinePoint]
    let tint: Color
    let unit: String
    let axisLabel: String
    let accessibilityLabel: String

    @State private var selectedIndex: Int?

    init(
        points: [(date: Date, value: Double)],
        tint: Color,
        unit: String,
        axisLabel: String,
        accessibilityLabel: String
    ) {
        self.points = points.map { LinePoint(date: $0.date, value: $0.value) }
        self.tint = tint
        self.unit = unit
        self.axisLabel = axisLabel
        self.accessibilityLabel = accessibilityLabel
    }

    var body: some View {
        if points.isEmpty {
            Text(String(localized: "No synced data yet"))
                .foregroundStyle(.secondary)
        } else {
            VStack(spacing: 8) {
                chart
                if let selected = selectedPoint {
                    Text(label(for: selected))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var chart: some View {
        Chart(points, id: \.date) { point in
            LineMark(
                x: .value(String(localized: "Time"), point.date),
                y: .value(axisLabel, point.value)
            )
            .foregroundStyle(tint)
            if point.date == points.first?.date, let selected = selectedPoint {
                RuleMark(x: .value(String(localized: "Selected"), selected.date))
                    .foregroundStyle(.secondary)
            }
            if let selected = selectedPoint, selected.date == point.date {
                PointMark(
                    x: .value(String(localized: "Time"), point.date),
                    y: .value(axisLabel, point.value)
                )
                .foregroundStyle(tint)
                .symbolSize(120)
            }
        }
        .chartOverlay { proxy in
            GeometryReader { _ in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                select(at: value.location.x, proxy: proxy)
                            }
                            .onEnded { value in
                                // A tap without movement selects as well;
                                // the selection is kept after the finger lifts.
                                if value.translation == .zero {
                                    select(at: value.location.x, proxy: proxy)
                                }
                            }
                    )
            }
        }
        .frame(height: 160)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        // Transparent background so the glass card surface shows through.
        .chartBackground { _ in Rectangle().fill(.clear) }
        .accessibilityLabel(accessibilityLabel)
    }

    private var selectedPoint: LinePoint? {
        guard let selectedIndex, points.indices.contains(selectedIndex) else { return nil }
        return points[selectedIndex]
    }

    /// Selects the sample nearest to the touched x position.
    private func select(at x: CGFloat, proxy: ChartProxy) {
        guard let date = proxy.value(atX: x, as: Date.self) else { return }
        selectedIndex = points.indices.min(by: {
            abs(points[$0].date.timeIntervalSince(date)) < abs(points[$1].date.timeIntervalSince(date))
        })
    }

    /// Exact date and value of the selected sample, e.g. "Tue 14:00 — 142 bpm".
    private func label(for point: LinePoint) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE HH:mm"
        return String(
            format: NSLocalizedString(
                "%@ — %@ %@",
                comment: "Chart selection label: date, value, unit"
            ),
            formatter.string(from: point.date),
            formatValue(point.value),
            unit
        )
    }

    private func formatValue(_ value: Double) -> String {
        if value.rounded() == value {
            return "\(Int(value))"
        }
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 1
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}
