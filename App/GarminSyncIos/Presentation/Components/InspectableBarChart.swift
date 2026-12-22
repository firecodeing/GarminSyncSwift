import Charts
import SwiftUI

/// Metric-agnostic bar chart with the Apple Health-style treatment: visible
/// axes with value labels, horizontal gridlines behind the bars, a 200pt
/// height, an average/min/max annotation strip, per-point tint and label
/// overrides (monthly buckets, hourly stress bars), optional activity
/// markers as dots along the bottom axis, and tap/drag scrub inspection with
/// selected-bar dimming. Missing data shows a "No synced data for this
/// period" placeholder — values are never fabricated.
struct InspectableBarChart: View {
    /// One bar: the bucket date, its value, and optional per-point overrides.
    struct BarPoint: Identifiable {
        let day: Date
        let value: Double
        let tint: Color?
        let label: String?

        var id: Date { day }

        init(day: Date, value: Double, tint: Color? = nil, label: String? = nil) {
            self.day = day
            self.value = value
            self.tint = tint
            self.label = label
        }
    }

    let title: String
    let unit: String
    let tint: Color
    let points: [BarPoint]
    /// Activity marker dates rendered as dots along the bottom axis.
    let markers: [Date]

    @State private var selectedIndex: Int?

    init(
        title: String,
        unit: String,
        tint: Color,
        points: [BarPoint],
        markers: [Date] = []
    ) {
        self.title = title
        self.unit = unit
        self.tint = tint
        self.points = points
        self.markers = markers
    }

    var body: some View {
        if points.isEmpty {
            Text("No synced data for this period")
                .foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ChartSummaryStrip(values: points.map(\.value), unit: unit)
                chartView
                if let selected = selectedPoint {
                    Text(label(for: selected))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var chartView: some View {
        Chart(points, id: \.day) { point in
            BarMark(
                x: .value(title, point.day),
                y: .value(unit, point.value)
            )
            .foregroundStyle(barStyle(for: point))
        }
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel(format: xLabelFormat)
            }
        }
        .chartYAxis {
            AxisMarks { _ in
                AxisGridLine()
                AxisValueLabel()
            }
        }
        .chartOverlay { proxy in
            scrubOverlay(proxy: proxy)
        }
        .frame(height: 200)
        // Transparent background so the glass card surface shows through.
        .chartBackground { _ in Rectangle().fill(.clear) }
        .accessibilityLabel("\(title) bar chart: \(accessibilitySummary)")
    }

    /// Tap/drag scrub overlay with the activity markers as dots along the
    /// bottom axis. The touch x position is mapped relative to the plot area
    /// through the chart proxy to the nearest bar; the selection is kept
    /// after the finger lifts.
    private func scrubOverlay(proxy: ChartProxy) -> some View {
        GeometryReader { geometry in
            let plotFrame = proxy.plotFrame.flatMap { geometry[$0] }
                ?? CGRect(origin: .zero, size: geometry.size)
            Rectangle()
                .fill(.clear)
                .contentShape(Rectangle())
                .overlay(alignment: .bottom) {
                    ForEach(markers, id: \.self) { marker in
                        if let x = proxy.position(forX: marker) {
                            Circle()
                                .fill(Color.accentColor)
                                .frame(width: 4, height: 4)
                                .offset(x: plotFrame.origin.x + x - geometry.size.width / 2)
                        }
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            select(at: value.location.x - plotFrame.origin.x, proxy: proxy)
                        }
                        .onEnded { value in
                            // A tap without movement selects as well;
                            // the selection is kept after the finger lifts.
                            if value.translation == .zero {
                                select(at: value.location.x - plotFrame.origin.x, proxy: proxy)
                            }
                        }
                )
        }
    }

    private var selectedPoint: BarPoint? {
        guard let selectedIndex, points.indices.contains(selectedIndex) else { return nil }
        return points[selectedIndex]
    }

    /// Dims every bar except the selected one; a per-point tint override
    /// wins over the default tint.
    private func barStyle(for point: BarPoint) -> AnyShapeStyle {
        let base = point.tint ?? tint
        if let selected = selectedPoint, selected.id != point.id {
            return AnyShapeStyle(base.opacity(0.35))
        }
        return AnyShapeStyle(base)
    }

    /// Selects the bar nearest to the touched plot-relative x position.
    private func select(at x: CGFloat, proxy: ChartProxy) {
        guard let date = proxy.value(atX: x, as: Date.self) else { return }
        selectedIndex = points.indices.min(by: {
            abs(points[$0].day.timeIntervalSince(date)) < abs(points[$1].day.timeIntervalSince(date))
        })
    }

    /// Exact bucket and value of the selected bar, e.g. "Wednesday — 8,432 steps".
    private func label(for point: BarPoint) -> String {
        if let override = point.label {
            return "\(override) — \(formatValue(point.value)) \(unit)"
        }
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

    /// X-axis label format, inferred from the visible span: clock times for
    /// spans up to two days, weekday names for a week, calendar dates for
    /// longer spans.
    private var xLabelFormat: Date.FormatStyle {
        guard let first = points.first?.day, let last = points.last?.day else {
            return .dateTime.weekday(.abbreviated)
        }
        let span = last.timeIntervalSince(first)
        if span <= 2 * 24 * 60 * 60 {
            return .dateTime.hour().minute()
        }
        if span <= 8 * 24 * 60 * 60 {
            return .dateTime.weekday(.abbreviated)
        }
        return .dateTime.month(.abbreviated).day()
    }

    private var accessibilitySummary: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"
        return points.map { point in
            "\(formatter.string(from: point.day)): \(formatValue(point.value))"
        }.joined(separator: ", ")
    }
}
