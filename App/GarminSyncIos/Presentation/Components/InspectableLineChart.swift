import Charts
import SwiftUI

/// Metric-agnostic line chart with the Apple Health-style treatment: visible
/// x-axis time labels and y-axis value ticks, horizontal gridlines behind
/// the marks, a gradient area fill under the line, a fixed chart height, an
/// average/min/max annotation strip, an optional shaded reference band, and
/// tap/drag scrub inspection that keeps the selected point's exact date and
/// value. Missing data shows a "No synced data for this period" placeholder
/// — values are never fabricated. Axis and gridline colors come from the
/// Field Instrument palette so the chart sits directly on the page
/// background without a card surface.
struct InspectableLineChart: View {
    /// One chart point: a timestamp and its value.
    struct LinePoint: Identifiable {
        let timestamp: Date
        let value: Double

        var id: Date { timestamp }

        init(timestamp: Date, value: Double) {
            self.timestamp = timestamp
            self.value = value
        }
    }

    let points: [LinePoint]
    let unit: String
    let tint: Color
    /// Fixed y domain (e.g. body battery 0...100); nil auto-scales.
    let yDomain: ClosedRange<Double>?
    /// Shaded horizontal band behind the line (e.g. the persisted HRV
    /// baseline balanced range); nil when no reference range exists.
    let referenceBand: (lower: Double, upper: Double)?

    @State private var selectedIndex: Int?

    init(
        points: [LinePoint],
        unit: String,
        tint: Color,
        yDomain: ClosedRange<Double>? = nil,
        referenceBand: (lower: Double, upper: Double)? = nil
    ) {
        self.points = points
        self.unit = unit
        self.tint = tint
        self.yDomain = yDomain
        self.referenceBand = referenceBand
    }

    var body: some View {
        if points.isEmpty {
            Text("No synced data for this period")
                .font(FieldType.body)
                .foregroundStyle(FieldPalette.labelSecondary)
        } else {
            VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
                ChartSummaryStrip(values: points.map(\.value), unit: unit)
                chartView
                if let selected = selectedPoint {
                    Text(label(for: selected))
                        .font(FieldType.caption)
                        .foregroundStyle(FieldPalette.labelSecondary)
                }
            }
        }
    }

    @ViewBuilder
    private var chartView: some View {
        let base = Chart(points, id: \.timestamp) { point in
            if let band = referenceBand {
                AreaMark(
                    x: .value("Time", point.timestamp),
                    yStart: .value("Lower", band.lower),
                    yEnd: .value("Upper", band.upper)
                )
                .foregroundStyle(FieldPalette.labelSecondary.opacity(0.15))
            }
            AreaMark(
                x: .value("Time", point.timestamp),
                y: .value(unit, point.value)
            )
            .foregroundStyle(
                LinearGradient(
                    colors: [tint.opacity(0.35), tint.opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            LineMark(
                x: .value("Time", point.timestamp),
                y: .value(unit, point.value)
            )
            .foregroundStyle(tint)
            if let selected = selectedPoint, selected.timestamp == point.timestamp {
                RuleMark(x: .value("Selected", selected.timestamp))
                    .foregroundStyle(FieldPalette.labelSecondary)
                PointMark(
                    x: .value("Time", selected.timestamp),
                    y: .value(unit, selected.value)
                )
                .foregroundStyle(FieldPalette.garminBlue)
                .symbolSize(120)
            }
        }
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel(format: xLabelFormat)
                    .foregroundStyle(FieldPalette.labelSecondary)
            }
        }
        .chartYAxis {
            AxisMarks { _ in
                AxisGridLine()
                    .foregroundStyle(FieldPalette.labelSecondary.opacity(0.3))
                AxisValueLabel()
                    .foregroundStyle(FieldPalette.labelSecondary)
            }
        }
        .chartOverlay { proxy in
            scrubOverlay(proxy: proxy)
        }
        .frame(height: FieldLayout.chartHeight)
        // Transparent background so the page background shows through.
        .chartBackground { _ in Rectangle().fill(.clear) }
        .accessibilityLabel(accessibilitySummary)

        if let yDomain {
            base.chartYScale(domain: yDomain)
        } else {
            base
        }
    }

    /// Tap/drag scrub overlay: maps the touch x position (relative to the
    /// plot area) through the chart proxy to the nearest sample, and keeps
    /// the selection after the finger lifts.
    private func scrubOverlay(proxy: ChartProxy) -> some View {
        GeometryReader { geometry in
            let plotFrame = proxy.plotFrame.flatMap { geometry[$0] }
                ?? CGRect(origin: .zero, size: geometry.size)
            Rectangle()
                .fill(.clear)
                .contentShape(Rectangle())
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

    private var selectedPoint: LinePoint? {
        guard let selectedIndex, points.indices.contains(selectedIndex) else { return nil }
        return points[selectedIndex]
    }

    /// Selects the sample nearest to the touched plot-relative x position.
    private func select(at x: CGFloat, proxy: ChartProxy) {
        guard let date = proxy.value(atX: x, as: Date.self) else { return }
        selectedIndex = points.indices.min(by: {
            abs(points[$0].timestamp.timeIntervalSince(date))
                < abs(points[$1].timestamp.timeIntervalSince(date))
        })
    }

    /// Exact date and value of the selected sample, e.g. "Tue 14:00 — 142 bpm".
    private func label(for point: LinePoint) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE HH:mm"
        return String(
            format: NSLocalizedString(
                "%@ — %@ %@",
                comment: "Selected chart point: date, value and unit"
            ),
            formatter.string(from: point.timestamp),
            formatValue(point.value),
            unit
        )
    }

    private func formatValue(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 1
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// X-axis label format, inferred from the visible span: clock times for
    /// spans up to two days, calendar dates beyond that.
    private var xLabelFormat: Date.FormatStyle {
        guard let first = points.first?.timestamp, let last = points.last?.timestamp else {
            return .dateTime.hour().minute()
        }
        let span = last.timeIntervalSince(first)
        if span <= 2 * 24 * 60 * 60 {
            return .dateTime.hour().minute()
        }
        return .dateTime.month(.abbreviated).day()
    }

    /// Accessibility summary mentioning the visible range and point count.
    private var accessibilitySummary: String {
        guard let first = points.first, let last = points.last else { return "" }
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, HH:mm"
        return String(
            format: NSLocalizedString(
                "%@ line chart from %@ to %@ with %d points. Tap or drag the chart to inspect a value.",
                comment: "Line chart accessibility summary"
            ),
            unit,
            formatter.string(from: first.timestamp),
            formatter.string(from: last.timestamp),
            points.count
        )
    }
}
