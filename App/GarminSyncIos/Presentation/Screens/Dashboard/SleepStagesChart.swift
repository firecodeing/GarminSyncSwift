import Charts
import SwiftUI

/// FieldPalette styling of one hypnogram stage, shared by the DAY sleep
/// stages chart and the WEEK/MONTH/YEAR stacked bars so both read with the
/// same stage colors.
enum SleepStageStyle {
    /// FieldPalette color of a stage: deep → indigo, rem → teal,
    /// light (Core) → garminBlue, awake → labelSecondary.
    static func color(for stage: String) -> Color {
        switch stage {
        case "deep":
            return FieldPalette.indigo
        case "rem":
            return FieldPalette.teal
        case "light":
            return FieldPalette.garminBlue
        default:
            return FieldPalette.labelSecondary
        }
    }

    /// Vertical gradient fill of a stage block, from the stage color to a
    /// softened variant of it.
    static func gradient(for stage: String) -> LinearGradient {
        let color = color(for: stage)
        return LinearGradient(
            colors: [color, color.opacity(0.55)],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// Connected, Apple Health-style sleep stages chart for the DAY view: each
/// stage event renders as a gradient-filled block at its stage level (Awake
/// at the top through Deep at the bottom), consecutive events are joined by
/// a connecting trace line, hour labels mark the x-axis and the four stage
/// titles pin the y-axis. A pinch zooms between fit-to-width and 3× and a
/// horizontal drag scrolls the zoomed chart inside its own horizontal
/// scroll view, leaving the page's vertical scrolling untouched. Tapping
/// the chart selects the nearest segment. All derivation (sorting, level
/// mapping, overlap clipping, window filtering) lives in the screen view
/// model — this view only renders the segments it is given.
struct SleepStagesChart: View {
    /// Maximum pinch zoom relative to the fit-to-width chart.
    private static let maxZoomScale: CGFloat = 3
    /// Width of the fixed y-axis stage title column.
    private static let axisLabelWidth: CGFloat = 52
    /// Plot height of the stages chart.
    private static let chartHeight: CGFloat = 150
    /// Height of the hour label row below the plot.
    private static let hourLabelHeight: CGFloat = 16
    /// Half the block height in stage-level units (levels are 1 apart, so a
    /// block spans 0.7 of a level slot).
    private static let blockHalfHeight = 0.35

    let segments: [StageSegment]
    let nightStart: Date
    let nightEnd: Date
    let hourTicks: [Date]
    let stageAxis: [StageAxisEntry]
    @Binding var selectedSegment: StageSegment?

    @State private var zoomScale: CGFloat = 1
    @State private var zoomScaleAtGestureStart: CGFloat = 1
    @State private var isZooming = false

    var body: some View {
        GeometryReader { geometry in
            let viewportWidth = max(geometry.size.width - Self.axisLabelWidth, 1)
            HStack(spacing: 0) {
                stageAxisLabels
                    .frame(width: Self.axisLabelWidth, height: Self.chartHeight)
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(spacing: FieldLayout.spacing4) {
                        chartView
                            .frame(width: viewportWidth * zoomScale, height: Self.chartHeight)
                        hourLabels(width: viewportWidth * zoomScale)
                    }
                }
            }
        }
        .frame(height: Self.chartHeight + FieldLayout.spacing4 + Self.hourLabelHeight)
        .gesture(magnifyGesture)
    }

    /// Fixed y-axis column pinning the four stage titles, top (awake) to
    /// bottom (deep). Each title is centered in an equal vertical slot so
    /// it aligns with its stage level of the plot (y domain -0.5...3.5).
    private var stageAxisLabels: some View {
        VStack(spacing: 0) {
            ForEach(stageAxis) { entry in
                Text(entry.title)
                    .font(FieldType.caption)
                    .foregroundStyle(FieldPalette.labelSecondary)
                    .frame(maxHeight: .infinity)
            }
        }
    }

    /// Hour labels below the plot, positioned at each tick's fraction of
    /// the night span. Scrolls together with the zoomed chart.
    private func hourLabels(width: CGFloat) -> some View {
        let span = max(nightEnd.timeIntervalSince(nightStart), 1)
        return ZStack(alignment: .leading) {
            ForEach(hourTicks, id: \.self) { tick in
                Text(DateFormatters.hourTickLabel(tick))
                    .font(FieldType.caption)
                    .foregroundStyle(FieldPalette.labelSecondary)
                    .offset(x: tick.timeIntervalSince(nightStart) / span * width - 14)
            }
        }
        .frame(width: width, height: Self.hourLabelHeight)
        .clipped()
    }

    /// The Swift Charts plot: hour gridlines behind, gradient-filled stage
    /// blocks at their level, and a trace line joining consecutive
    /// segments (vertical when contiguous, spanning gaps otherwise). The
    /// x domain is clamped so an inverted night window (end before start)
    /// cannot trap the ClosedRange precondition of the scale.
    private var chartView: some View {
        Chart(chartElements, id: \.id) { element in
            switch element.kind {
            case .gridline(let tick):
                RuleMark(x: .value("Time", tick))
                    .foregroundStyle(FieldPalette.labelSecondary.opacity(0.2))
            case .trace(let date, let level):
                LineMark(x: .value("Time", date), y: .value("Level", level))
                    .foregroundStyle(FieldPalette.labelSecondary)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round))
            case .block(let segment):
                RectangleMark(
                    xStart: .value("Start", segment.event.startDate),
                    xEnd: .value("End", segment.event.endDate),
                    yStart: .value("Level", segment.level - Self.blockHalfHeight),
                    yEnd: .value("Level", segment.level + Self.blockHalfHeight)
                )
                .foregroundStyle(SleepStageStyle.gradient(for: segment.event.stage))
                .opacity(isDimmed(segment) ? 0.4 : 1)
            }
        }
        .chartXScale(domain: nightStart...max(nightEnd, nightStart))
        .chartYScale(domain: -0.5...3.5)
        .chartOverlay { proxy in
            tapOverlay(proxy: proxy)
        }
        .accessibilityLabel(accessibilitySummary)
    }

    /// Plot elements in draw order: hour gridlines first, then per segment
    /// its two trace points and its block, so blocks cover the trace within
    /// themselves and only the connectors between segments stay visible.
    private var chartElements: [ChartElement] {
        var kinds: [ChartElement.Kind] = hourTicks.map { .gridline($0) }
        for segment in segments {
            kinds.append(.trace(date: segment.event.startDate, level: segment.level))
            kinds.append(.trace(date: segment.event.endDate, level: segment.level))
            kinds.append(.block(segment))
        }
        return kinds.enumerated().map { ChartElement(id: $0.offset, kind: $0.element) }
    }

    /// Pinch to zoom between fit-to-width (1×) and 3×. The zoom scales the
    /// chart inside its horizontal scroll view, so panning the zoomed chart
    /// is a plain horizontal drag.
    private var magnifyGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                if !isZooming {
                    zoomScaleAtGestureStart = zoomScale
                    isZooming = true
                }
                zoomScale = min(max(zoomScaleAtGestureStart * value.magnification, 1), Self.maxZoomScale)
            }
            .onEnded { _ in
                isZooming = false
            }
    }

    /// Tap inspection overlay: maps the tapped plot x position through the
    /// chart proxy to a date and selects the nearest segment. A tap gesture
    /// leaves horizontal scrolling and the page's vertical scrolling
    /// untouched.
    private func tapOverlay(proxy: ChartProxy) -> some View {
        GeometryReader { geometry in
            let plotFrame = proxy.plotFrame.flatMap { geometry[$0] }
                ?? CGRect(origin: .zero, size: geometry.size)
            Rectangle()
                .fill(.clear)
                .contentShape(Rectangle())
                .onTapGesture { location in
                    selectSegment(at: location.x - plotFrame.origin.x, proxy: proxy)
                }
        }
    }

    /// Selects the segment nearest to the tapped plot-relative x position.
    private func selectSegment(at x: CGFloat, proxy: ChartProxy) {
        guard let date = proxy.value(atX: x, as: Date.self) else { return }
        guard let nearest = segments.min(by: { distance(to: $0, from: date) < distance(to: $1, from: date) }) else {
            return
        }
        selectedSegment = nearest
    }

    /// Distance from a date to a segment's time range (0 inside it).
    private func distance(to segment: StageSegment, from date: Date) -> TimeInterval {
        if date < segment.event.startDate {
            return segment.event.startDate.timeIntervalSince(date)
        }
        if date > segment.event.endDate {
            return date.timeIntervalSince(segment.event.endDate)
        }
        return 0
    }

    /// Dims the blocks when a segment is selected, highlighting the
    /// selection without adding stroke chrome to the marks.
    private func isDimmed(_ segment: StageSegment) -> Bool {
        guard let selectedSegment else { return false }
        return selectedSegment.id != segment.id
    }

    /// Display title of a stage, resolved through the pinned axis entries.
    private func stageTitle(for stage: String) -> String {
        stageAxis.first { $0.stage == stage }?.title ?? stage
    }

    /// VoiceOver summary of the night: total asleep time and the per-stage
    /// breakdown (individual chart marks are not VoiceOver-navigable).
    private var accessibilitySummary: String {
        var durations: [String: TimeInterval] = [:]
        for segment in segments {
            let duration = segment.event.endDate.timeIntervalSince(segment.event.startDate)
            durations[segment.event.stage, default: 0] += duration
        }
        let asleep = durations.filter { $0.key != "awake" }.reduce(0) { $0 + $1.value }
        let breakdown = ["deep", "light", "rem", "awake"]
            .map { stage in
                "\(stageTitle(for: stage)) \(DurationFormatters.detailed(durations[stage] ?? 0))"
            }
            .joined(separator: ", ")
        return String(
            format: NSLocalizedString(
                "Sleep stages chart. Total asleep %@: %@.",
                comment: "Sleep stages chart accessibility summary"
            ),
            DurationFormatters.detailed(asleep),
            breakdown
        )
    }

    // MARK: - Nested types

    /// One plot element of the stages chart, identified by its position in
    /// the draw order.
    private struct ChartElement: Identifiable {
        enum Kind {
            case gridline(Date)
            case trace(date: Date, level: Double)
            case block(StageSegment)
        }

        let id: Int
        let kind: Kind
    }
}
