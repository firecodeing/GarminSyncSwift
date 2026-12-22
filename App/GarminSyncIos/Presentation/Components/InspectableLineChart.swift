import Charts
import SwiftUI

/// Heart-rate line chart with tap/scrub inspection: a tap or drag on the
/// chart area is mapped through the chart proxy to the nearest sample, a
/// marker line and point follow the touch, and a label shows the exact date
/// and value. The selection is held in state, so the indicator and label
/// persist after the finger lifts.
struct InspectableLineChart: View {
    let points: [HeartRatePoint]
    let unit: String

    @State private var selectedIndex: Int?

    init(points: [HeartRatePoint], unit: String = "bpm") {
        self.points = points
        self.unit = unit
    }

    var body: some View {
        if points.isEmpty {
            Text("No synced data yet")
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
        Chart(points, id: \.timestamp) { point in
            LineMark(
                x: .value("Time", point.timestamp),
                y: .value("Heart Rate (bpm)", Double(point.heartRate))
            )
            .foregroundStyle(Color(.systemRed))
            if point.timestamp == points.first?.timestamp, let selected = selectedPoint {
                RuleMark(x: .value("Selected", selected.timestamp))
                    .foregroundStyle(.secondary)
            }
            if let selected = selectedPoint, selected.timestamp == point.timestamp {
                PointMark(
                    x: .value("Time", point.timestamp),
                    y: .value("Heart Rate (bpm)", Double(point.heartRate))
                )
                .foregroundStyle(Color(.systemRed))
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
        .accessibilityLabel(
            "Heart rate line chart for the last 24 hours with \(points.count) samples"
        )
    }

    private var selectedPoint: HeartRatePoint? {
        guard let selectedIndex, points.indices.contains(selectedIndex) else { return nil }
        return points[selectedIndex]
    }

    /// Selects the sample nearest to the touched x position.
    private func select(at x: CGFloat, proxy: ChartProxy) {
        guard let date = proxy.value(atX: x, as: Date.self) else { return }
        selectedIndex = points.indices.min(by: {
            abs(points[$0].timestamp.timeIntervalSince(date))
                < abs(points[$1].timestamp.timeIntervalSince(date))
        })
    }

    /// Exact date and value of the selected sample, e.g. "Tue 14:00 — 142 bpm".
    private func label(for point: HeartRatePoint) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE HH:mm"
        return "\(formatter.string(from: point.timestamp)) — \(point.heartRate) \(unit)"
    }
}
