import Charts
import SwiftUI

/// Daily bar chart with tap/scrub inspection: a tap or drag on the chart
/// area is mapped through the chart proxy to the nearest day, the selected
/// bar is highlighted, and a label shows the exact day and value. The
/// selection is held in state, so the highlight and label persist after
/// the finger lifts.
struct InspectableBarChart: View {
    /// One daily bar: the day and its value.
    private struct BarPoint: Identifiable {
        let day: Date
        let value: Double

        var id: Date { day }
    }

    let title: String
    let unit: String
    let tint: Color
    private let points: [BarPoint]

    @State private var selectedIndex: Int?

    init(title: String, unit: String, tint: Color, points: [(day: Date, value: Double)]) {
        self.title = title
        self.unit = unit
        self.tint = tint
        self.points = points.map { BarPoint(day: $0.day, value: $0.value) }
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
        Chart(points, id: \.day) { point in
            BarMark(
                x: .value("Day", point.day),
                y: .value(unit, point.value)
            )
            .foregroundStyle(barStyle(for: point))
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
        .accessibilityLabel("\(title) bar chart: \(accessibilitySummary)")
    }

    private var selectedPoint: BarPoint? {
        guard let selectedIndex, points.indices.contains(selectedIndex) else { return nil }
        return points[selectedIndex]
    }

    /// Dims every bar except the selected one.
    private func barStyle(for point: BarPoint) -> AnyShapeStyle {
        if let selected = selectedPoint, selected.id != point.id {
            return AnyShapeStyle(tint.opacity(0.35))
        }
        return AnyShapeStyle(tint)
    }

    /// Selects the day nearest to the touched x position.
    private func select(at x: CGFloat, proxy: ChartProxy) {
        guard let date = proxy.value(atX: x, as: Date.self) else { return }
        selectedIndex = points.indices.min(by: {
            abs(points[$0].day.timeIntervalSince(date)) < abs(points[$1].day.timeIntervalSince(date))
        })
    }

    /// Exact day and value of the selected bar, e.g. "Wednesday — 8,432 steps".
    private func label(for point: BarPoint) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE"
        return "\(formatter.string(from: point.day)) — \(formatValue(point.value)) \(unit)"
    }

    private func formatValue(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 1
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    private var accessibilitySummary: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"
        return points.map { point in
            "\(formatter.string(from: point.day)): \(formatValue(point.value))"
        }.joined(separator: ", ")
    }
}
