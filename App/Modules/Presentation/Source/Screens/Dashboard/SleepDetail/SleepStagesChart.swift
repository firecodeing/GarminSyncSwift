import Charts
import Domain
import SwiftUI

/// One connected hypnogram segment: a stage event positioned at its stage
/// level on the sleep stages chart. Defined here (with the chart that
/// consumes it) rather than the screen view model; the chart is deleted
/// with the Field system in stage 7.
struct StageSegment: Identifiable, Equatable {
    let event: MyDayStatsSnapshot.SleepStageEvent
    /// Y-axis level of the stage: awake = 3 (top) through deep = 0 (bottom).
    let level: Double

    var id: Date { event.startDate }
}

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
/// stage event renders as a filled block at its stage level (Awake at the
/// top through Deep at the bottom) with a darker border, consecutive blocks
/// are joined by fixed-width connectors with concave fillets at the
/// transitions, an adaptive time grid marks the x-axis and the stage titles
/// pin the plot's leading edge. Pinch zooms and drag scrolls through a
/// manually driven visible range with inertia, double-tapping resets, and
/// tapping a block selects it. All derivation (sorting, level mapping,
/// overlap clipping, window filtering) lives in the screen view model — this
/// view only renders the segments it is given.
///
/// Swift Charts has no API for connecting lines between marks, so the whole
/// chart is built from `RectangleMark`s drawn in a specific order:
/// 1. Corner patches and fillet squares square off the bar corners next to
///    each connector.
/// 2. Fillet cutouts carve the concave corner between a connector and a bar.
/// 3. Connectors join one bar's center to the next one's.
/// 4. Outlines sit under each bar, wider than the bar by the border width.
/// 5. Fills are the bars themselves.
/// 6. Row lines go on top: they cross connectors (like in Health) and hide
///    the fillet cutouts.
struct SleepStagesChart: View {
    let segments: [StageSegment]
    let nightStart: Date
    let nightEnd: Date
    @Binding var selectedSegment: StageSegment?

    @Environment(\.colorScheme) private var colorScheme

    /// Visible part of the night domain, `nil` shows the whole night.
    @State private var visibleRange: ClosedRange<Date>?
    @State private var zoomStartRange: ClosedRange<Date>?
    @State private var dragStartRange: ClosedRange<Date>?
    /// Set by a pinch, so the drag recognized together with it doesn't scroll or fling.
    @State private var isZooming = false
    @State private var isDragging = false
    /// Inertia and reset are animated frame by frame: animating the scale domain with `withAnimation`
    /// moves marks but snaps the axis.
    @State private var animationTask: Task<Void, Never>?

    private let minimumVisibleDuration: TimeInterval = 20 * 60
    private let borderWidth: CGFloat = 5.0 / 3.0
    private var connectorWidth: CGFloat { borderWidth * 2 }
    private let filletRadius: CGFloat = 4
    private let cornerRadius: CGFloat = 6.75
    private let fillCornerRadius: CGFloat = 6
    private let gridLineWidth: CGFloat = 1.0 / 3.0
    private let tickLength: CGFloat = 46.0 / 3.0

    var body: some View {
        GeometryReader { proxy in
            chart(plotWidth: proxy.size.width)
        }
        .frame(height: FieldLayout.chartHeight)
        .accessibilityChartDescriptor(
            SleepStagesChartAccessibility(
                segments: segments,
                nightStart: nightStart,
                nightEnd: nightEnd,
                summary: accessibilitySummary
            )
        )
    }

    // MARK: - Chart

    private func chart(plotWidth: CGFloat) -> some View {
        Chart {
            let corners = fillets(plotWidth: plotWidth).filter { isVisible($0.date, $0.date) }
            let visibleSegments = segments.filter { isVisible($0.start, $0.end) }
            let visibleTransitions = transitions.filter { isVisible($0.date, $0.date) }

            ForEach(corners) { fillet in
                cornerPatch(for: fillet)
                filletSquare(for: fillet)
            }
            ForEach(corners) { fillet in
                filletCutout(for: fillet)
            }
            ForEach(visibleTransitions) { transition in
                connector(for: transition)
            }
            ForEach(visibleSegments) { segment in
                outline(for: segment)
            }
            ForEach(visibleSegments) { segment in
                fill(for: segment)
            }

            // Row lines go on top: they cross connectors (like in Health) and hide fillet cutouts.
            ForEach(SleepStageDescriptor.all) { stage in
                RuleMark(y: .value("Row", stage.row))
                    .foregroundStyle(stage == .awake ? .clear : gridColor)
                    .lineStyle(StrokeStyle(lineWidth: gridLineWidth))
                    .accessibilityHidden(true)
            }
            RuleMark(y: .value("Row", 0))
                .foregroundStyle(gridColor)
                .lineStyle(StrokeStyle(lineWidth: gridLineWidth))
                .accessibilityHidden(true)
        }
        .chartXScale(domain: currentRange)
        .chartYScale(domain: 0...4)
        .chartYAxis(.hidden)
        .chartPlotStyle { $0.clipped() }
        .chartXAxis {
            AxisMarks(values: gridDates) { value in
                let stroke = StrokeStyle(lineWidth: 0.5, dash: [2, 2], dashPhase: 4.0 / 3.0)
                AxisGridLine(stroke: stroke)
                    .foregroundStyle(verticalGridColor)
                AxisTick(length: tickLength, stroke: stroke)
                    .foregroundStyle(verticalGridColor)
                if let date = value.as(Date.self) {
                    AxisValueLabel(anchor: .topLeading, horizontalSpacing: 3, verticalSpacing: 0) {
                        Text(DateFormatters.hourTickLabel(date))
                            .font(FieldType.caption)
                            .foregroundStyle(axisLabelColor)
                    }
                }
            }
        }
        .chartOverlay { proxy in
            ZStack(alignment: .topLeading) {
                edgeMarks(proxy: proxy)
                stageLabels(proxy: proxy)
            }
            .allowsHitTesting(false)
            .overlay {
                tapOverlay(proxy: proxy)
            }
            .overlay(alignment: .topTrailing) {
                resetAffordance
            }
        }
        // A single Metal layer instead of hundreds of separate shape layers.
        .drawingGroup()
        .modifier(ZoomAndScroll(plotWidth: plotWidth, chart: self))
    }

    private var gridColor: Color {
        SleepStagesChartPalette.gridColor(colorScheme: colorScheme)
    }

    private var verticalGridColor: Color {
        SleepStagesChartPalette.verticalGridColor(colorScheme: colorScheme)
    }

    private var axisLabelColor: Color {
        SleepStagesChartPalette.axisLabelColor(colorScheme: colorScheme)
    }

    private var borderGradient: BorderGradient {
        BorderGradient.continuous(colorScheme: colorScheme)
    }

    // MARK: - Overlay

    /// Solid lines at the start and the end of the night, and the first time
    /// label. Charts randomly drops axis marks on the scale boundary, so
    /// they're drawn here.
    private func edgeMarks(proxy: ChartProxy) -> some View {
        GeometryReader { geometry in
            let frame = geometry[proxy.plotAreaFrame]
            let edges = nightStart == nightEnd ? [nightStart] : [nightStart, nightEnd]
            ForEach(edges, id: \.self) { date in
                // A point of tolerance keeps the edge visible in the last frames of an animated reset.
                if let x = proxy.position(forX: date), x >= -1, x <= frame.width + 1 {
                    Rectangle()
                        .fill(verticalGridColor)
                        .frame(width: 0.5, height: frame.height + tickLength)
                        .offset(x: frame.minX + x - 0.25, y: frame.minY)
                    if date == nightStart {
                        Text(DateFormatters.hourTickLabel(date))
                            .font(FieldType.caption)
                            .foregroundStyle(axisLabelColor)
                            .fixedSize()
                            .offset(x: frame.minX + x + 3, y: frame.maxY)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Pinned to the leading edge of the plot, so they stay in place while scrolling.
    private func stageLabels(proxy: ChartProxy) -> some View {
        GeometryReader { geometry in
            let frame = geometry[proxy.plotAreaFrame]
            ForEach(SleepStageDescriptor.all) { stage in
                if let y = proxy.position(forY: stage.row) {
                    Text(stage.title)
                        .font(FieldType.caption)
                        .foregroundStyle(gridColor)
                        .fixedSize()
                        .offset(x: frame.minX + 17.0 / 3.0, y: frame.minY + y + 10.0 / 3.0)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Reset affordance, shown while zoomed as a fallback for the
    /// double-tap reset when gesture arbitration is ambiguous.
    @ViewBuilder
    private var resetAffordance: some View {
        if visibleRange != nil {
            Button(String(localized: "Reset zoom"), action: resetZoom)
                .font(FieldType.caption)
        }
    }

    /// Tap inspection overlay: maps the tapped plot x position through the
    /// chart proxy to a date and selects the nearest segment. A tap gesture
    /// leaves horizontal scrolling and the page's vertical scrolling
    /// untouched.
    private func tapOverlay(proxy: ChartProxy) -> some View {
        GeometryReader { geometry in
            let frame = geometry[proxy.plotAreaFrame]
            Rectangle()
                .fill(.clear)
                .contentShape(Rectangle())
                .onTapGesture { location in
                    selectSegment(at: location.x - frame.minX, proxy: proxy)
                }
        }
    }

    /// Selects the segment nearest to the tapped plot-relative x position.
    private func selectSegment(at x: CGFloat, proxy: ChartProxy) {
        guard let date = proxy.value(atX: x, as: Date.self) else { return }
        guard let nearest = segments.min(
            by: { distance(to: $0, from: date) < distance(to: $1, from: date) }
        ) else { return }
        selectedSegment = nearest
    }

    /// Distance from a date to a segment's time range (0 inside it).
    private func distance(to segment: StageSegment, from date: Date) -> TimeInterval {
        if date < segment.start {
            return segment.start.timeIntervalSince(date)
        }
        if date > segment.end {
            return date.timeIntervalSince(segment.end)
        }
        return 0
    }

    // MARK: - Connectors

    private var transitions: [SleepTransition] {
        Self.transitions(for: segments)
    }

    /// Connectors only at contiguous boundaries: a connector joins one
    /// bar's center to the next one's, which only makes sense when the
    /// previous segment ends exactly where the next starts. At a time gap
    /// there is no shared edge to join, so no connector is drawn — the
    /// same contiguity rule the fillets use.
    static func transitions(for segments: [StageSegment]) -> [SleepTransition] {
        zip(segments, segments.dropFirst()).compactMap { previous, next in
            guard previous.end == next.start else { return nil }
            return SleepTransition(date: next.start, from: previous, to: next)
        }
    }

    @ChartContentBuilder
    private func connector(for transition: SleepTransition) -> some ChartContent {
        let top = transition.upper.descriptor
        let bottom = transition.lower.descriptor
        RectangleMark(
            x: .value("Time", transition.date),
            yStart: .value("Stage", bottom.barCenter),
            yEnd: .value("Stage", top.barCenter),
            width: .fixed(connectorWidth)
        )
        .foregroundStyle(borderGradient.gradient(from: top.barCenter, to: bottom.barCenter))
        .accessibilityHidden(true)
    }

    // MARK: - Fillets

    private func fillets(plotWidth: CGFloat) -> [SleepFillet] {
        Self.fillets(
            for: segments,
            plotWidth: plotWidth,
            visibleDuration: currentDuration,
            connectorWidth: connectorWidth,
            maxRadius: filletRadius
        )
    }

    /// Fillets at the segment ends whose neighbor touches it in time.
    /// Connectors are drawn at the next segment's start, so at a gapped
    /// boundary (a time gap between consecutive segments) the end fillet
    /// would be orphaned with no connector beside it: both fillets of a
    /// gapped boundary are skipped.
    static func fillets(
        for segments: [StageSegment],
        plotWidth: CGFloat,
        visibleDuration: TimeInterval,
        connectorWidth: CGFloat,
        maxRadius: CGFloat
    ) -> [SleepFillet] {
        let pointsPerSecond = plotWidth / visibleDuration
        return segments.indices.flatMap { index -> [SleepFillet] in
            let segment = segments[index]
            let previous = index > 0 ? segments[index - 1] : nil
            let next = index < segments.count - 1 ? segments[index + 1] : nil
            let width = segment.duration * pointsPerSecond
            var result = [SleepFillet]()
            // Start boundary: contiguous only when the previous segment ends here.
            if let previous, previous.end == segment.start {
                if let fillet = Self.fillet(
                    date: segment.start,
                    horizontal: 1,
                    segment: segment,
                    neighbor: previous,
                    opposite: next,
                    width: width,
                    connectorWidth: connectorWidth,
                    maxRadius: maxRadius
                ) {
                    result.append(fillet)
                }
            }
            // End boundary: contiguous only when the next segment starts here.
            if let next, segment.end == next.start {
                if let fillet = Self.fillet(
                    date: segment.end,
                    horizontal: -1,
                    segment: segment,
                    neighbor: next,
                    opposite: previous,
                    width: width,
                    connectorWidth: connectorWidth,
                    maxRadius: maxRadius
                ) {
                    result.append(fillet)
                }
            }
            return result
        }
    }

    /// Concave fillet at one end of a segment, nil when there is no room for
    /// one (the segment is narrower than the connector).
    static func fillet(
        date: Date,
        horizontal: CGFloat,
        segment: StageSegment,
        neighbor: StageSegment,
        opposite: StageSegment?,
        width: CGFloat,
        connectorWidth: CGFloat,
        maxRadius: CGFloat
    ) -> SleepFillet? {
        let isUpper = segment.level > neighbor.level
        // Connectors on both ends leave the same edge, so they share the free space.
        let sharesEdge = opposite.map { (segment.level > $0.level) == isUpper } ?? false
        let available = (width - connectorWidth) / (sharesEdge ? 2 : 1)
        let radius = min(maxRadius, available)
        guard radius > 0.3 else { return nil }
        return SleepFillet(
            date: date,
            segment: segment,
            radius: radius,
            horizontal: horizontal,
            vertical: isUpper ? 1 : -1
        )
    }

    /// Squares off the bar's rounded corner next to the connector. Covers the nearest quarter of the bar.
    @ChartContentBuilder
    private func cornerPatch(for fillet: SleepFillet) -> some ChartContent {
        let segment = fillet.segment
        let descriptor = segment.descriptor
        let middle = segment.start.addingTimeInterval(segment.duration / 2)
        let isLeading = fillet.horizontal > 0
        let bottom = fillet.vertical > 0 ? descriptor.barStart : descriptor.barCenter
        let top = fillet.vertical > 0 ? descriptor.barCenter : descriptor.barEnd
        RectangleMark(
            xStart: .value("Start", isLeading ? segment.start : middle),
            xEnd: .value("End", isLeading ? middle : segment.end),
            yStart: .value("Stage", bottom),
            yEnd: .value("Stage", top)
        )
        .foregroundStyle(borderGradient.gradient(from: top, to: bottom))
        .offset(xStart: isLeading ? -borderWidth : 0, xEnd: isLeading ? 0 : borderWidth)
        .accessibilityHidden(true)
    }

    @ChartContentBuilder
    private func filletSquare(for fillet: SleepFillet) -> some ChartContent {
        RectangleMark(
            x: .value("Time", fillet.date),
            y: .value("Stage", fillet.edge),
            width: .fixed(fillet.radius),
            height: .fixed(fillet.radius)
        )
        .foregroundStyle(borderGradient.color(at: fillet.edge).color)
        .offset(
            x: fillet.horizontal * (connectorWidth + fillet.radius) / 2,
            y: fillet.vertical * fillet.radius / 2
        )
        .accessibilityHidden(true)
    }

    @ChartContentBuilder
    private func filletCutout(for fillet: SleepFillet) -> some ChartContent {
        RectangleMark(
            x: .value("Time", fillet.date),
            y: .value("Stage", fillet.edge),
            width: .fixed(fillet.radius * 2),
            height: .fixed(fillet.radius * 2)
        )
        .foregroundStyle(FieldPalette.surface)
        .cornerRadius(fillet.radius)
        .offset(
            x: fillet.horizontal * (connectorWidth / 2 + fillet.radius),
            y: fillet.vertical * fillet.radius
        )
        .accessibilityHidden(true)
    }

    // MARK: - Bars

    @ChartContentBuilder
    private func outline(for segment: StageSegment) -> some ChartContent {
        let descriptor = segment.descriptor
        RectangleMark(
            xStart: .value("Start", segment.start),
            xEnd: .value("End", segment.end),
            yStart: .value("Stage", descriptor.barStart),
            yEnd: .value("Stage", descriptor.barEnd)
        )
        .foregroundStyle(borderGradient.gradient(from: descriptor.barEnd, to: descriptor.barStart))
        .cornerRadius(cornerRadius, style: .continuous)
        .offset(xStart: -borderWidth, xEnd: borderWidth)
        .accessibilityHidden(true)
    }

    @ChartContentBuilder
    private func fill(for segment: StageSegment) -> some ChartContent {
        let descriptor = segment.descriptor
        RectangleMark(
            xStart: .value("Start", segment.start),
            xEnd: .value("End", segment.end),
            yStart: .value("Stage", descriptor.barStart),
            yEnd: .value("Stage", descriptor.barEnd)
        )
        .foregroundStyle(SleepStagesChartPalette.fillColor(for: descriptor.stage, colorScheme: colorScheme))
        .cornerRadius(fillCornerRadius, style: .continuous)
        .offset(yStart: 1.5, yEnd: -borderWidth)
        .opacity(isDimmed(segment) ? 0.4 : 1)
        .accessibilityLabel(descriptor.title)
        .accessibilityValue(
            "\(DateFormatters.timeOfDay(segment.start)) – \(DateFormatters.timeOfDay(segment.end)), "
                + DurationFormatters.detailed(segment.duration)
        )
    }

    /// Dims the blocks when a segment is selected, highlighting the
    /// selection without adding stroke chrome to the marks.
    private func isDimmed(_ segment: StageSegment) -> Bool {
        guard let selectedSegment else { return false }
        return selectedSegment.id != segment.id
    }

    // MARK: - Visible range

    private var domain: ClosedRange<Date> { nightStart...nightEnd }

    private var currentRange: ClosedRange<Date> { visibleRange ?? domain }

    private var currentDuration: TimeInterval {
        currentRange.upperBound.timeIntervalSince(currentRange.lowerBound)
    }

    private var totalDuration: TimeInterval {
        domain.upperBound.timeIntervalSince(domain.lowerBound)
    }

    /// Marks outside of the visible range are skipped, the margin keeps connectors and fillets at the edges.
    private func isVisible(_ start: Date, _ end: Date) -> Bool {
        let margin = currentDuration * 0.05
        return end >= currentRange.lowerBound.addingTimeInterval(-margin)
            && start <= currentRange.upperBound.addingTimeInterval(margin)
    }

    // MARK: - Grid

    /// Grid values aligned to the stride, without the edges of the night.
    private var gridDates: [Date] {
        Self.gridDates(in: currentRange, domain: domain, strideMinutes: gridStrideInMinutes)
    }

    /// Denser grid when zoomed in.
    private var gridStrideInMinutes: Int {
        Self.gridStride(forDuration: currentDuration)
    }

    /// Grid stride in minutes for a visible duration: 120 min at 4 h or
    /// more, 60 min at 2 h, 30 min at 1 h, 15 min below.
    static func gridStride(forDuration duration: TimeInterval) -> Int {
        switch duration {
        case (4 * 3600)...:
            return 120
        case (2 * 3600)...:
            return 60
        case 3600...:
            return 30
        default:
            return 15
        }
    }

    /// Grid dates aligned to the stride within the visible range, excluding
    /// the edges of the night domain.
    static func gridDates(
        in range: ClosedRange<Date>,
        domain: ClosedRange<Date>,
        strideMinutes: Int
    ) -> [Date] {
        let stride = TimeInterval(strideMinutes * 60)
        let offset = range.lowerBound.timeIntervalSince(domain.lowerBound)
        var date = domain.lowerBound.addingTimeInterval((offset / stride).rounded(.up) * stride)
        var dates: [Date] = []
        while date <= range.upperBound {
            dates.append(date)
            date = date.addingTimeInterval(stride)
        }
        return dates.filter { $0 != domain.lowerBound && $0 != domain.upperBound }
    }

    // MARK: - Zoom and scroll

    // Charts' own scrolling loses the scroll position when the visible length changes in the same update,
    // so the visible range is driven manually through the x scale domain.

    fileprivate func zoom(by magnification: CGFloat, anchor: CGFloat) {
        animationTask?.cancel()
        isZooming = true
        let start = zoomStartRange ?? currentRange
        zoomStartRange = start
        let startDuration = start.upperBound.timeIntervalSince(start.lowerBound)
        let duration = min(max(startDuration / magnification, minimumVisibleDuration), totalDuration)
        // Keeps the time under the fingers in place.
        let anchorDate = start.lowerBound.addingTimeInterval(startDuration * anchor)
        let lowerBound = anchorDate.addingTimeInterval(-duration * anchor)
        visibleRange = Self.clamped(lowerBound...lowerBound.addingTimeInterval(duration), to: domain)
    }

    fileprivate func endZoom() {
        zoomStartRange = nil
        if !isDragging {
            isZooming = false
        }
    }

    /// True when a drag translation is dominantly horizontal: the chart
    /// scrolls with it. Vertical drags belong to the page's ScrollView, so
    /// the chart must not scroll or fling on them.
    static func isHorizontalDrag(translation: CGSize) -> Bool {
        abs(translation.width) > abs(translation.height)
    }

    fileprivate func scroll(by translation: CGSize, plotWidth: CGFloat) {
        // Vertical drags scroll the page, not the chart.
        guard Self.isHorizontalDrag(translation: translation) else { return }
        isDragging = true
        guard !isZooming, visibleRange != nil else { return }
        animationTask?.cancel()
        let start = dragStartRange ?? currentRange
        dragStartRange = start
        let secondsPerPoint = currentDuration / plotWidth
        visibleRange = Self.clamped(Self.shifted(start, by: -translation.width * secondsPerPoint), to: domain)
    }

    fileprivate func endScroll(translation: CGSize, predictedEnd: CGSize, plotWidth: CGFloat) {
        isDragging = false
        dragStartRange = nil
        guard !isZooming else {
            isZooming = false
            return
        }
        // Only horizontal drags fling; vertical drags belong to the page.
        guard Self.isHorizontalDrag(translation: translation), visibleRange != nil else { return }
        // Inertia: continue to the predicted end of the drag.
        let secondsPerPoint = currentDuration / plotWidth
        let momentum = predictedEnd.width - translation.width
        let target = Self.clamped(Self.shifted(currentRange, by: -momentum * secondsPerPoint), to: domain)
        animate(to: target, duration: 0.6)
    }

    fileprivate func resetZoom() {
        guard visibleRange != nil else { return }
        animate(to: domain, duration: 0.45) {
            visibleRange = nil
        }
    }

    private func animate(
        to target: ClosedRange<Date>,
        duration: TimeInterval,
        completion: @escaping () -> Void = {}
    ) {
        animationTask?.cancel()
        let start = currentRange
        animationTask = Task {
            let clock = ContinuousClock()
            let startTime = clock.now
            while !Task.isCancelled {
                let progress = min(startTime.duration(to: clock.now) / .seconds(duration), 1)
                if progress >= 1 {
                    visibleRange = target
                    completion()
                    return
                }
                // Ease out cubic.
                visibleRange = Self.interpolated(from: start, to: target, by: 1 - pow(1 - progress, 3))
                try? await Task.sleep(for: .milliseconds(8))
            }
        }
    }

    /// Moves the range inside the domain keeping its duration.
    static func clamped(_ range: ClosedRange<Date>, to domain: ClosedRange<Date>) -> ClosedRange<Date> {
        let duration = range.upperBound.timeIntervalSince(range.lowerBound)
        let latestStart = domain.upperBound.addingTimeInterval(-duration)
        let lowerBound = min(max(range.lowerBound, domain.lowerBound), latestStart)
        return lowerBound...lowerBound.addingTimeInterval(duration)
    }

    static func shifted(_ range: ClosedRange<Date>, by interval: TimeInterval) -> ClosedRange<Date> {
        range.lowerBound.addingTimeInterval(interval)...range.upperBound.addingTimeInterval(interval)
    }

    static func interpolated(
        from start: ClosedRange<Date>,
        to end: ClosedRange<Date>,
        by fraction: Double
    ) -> ClosedRange<Date> {
        func value(_ from: Date, _ to: Date) -> Date {
            from.addingTimeInterval(to.timeIntervalSince(from) * fraction)
        }
        return value(start.lowerBound, end.lowerBound)...value(start.upperBound, end.upperBound)
    }

    // MARK: - Accessibility

    /// VoiceOver summary of the night: total asleep time and the per-stage
    /// breakdown.
    private var accessibilitySummary: String {
        var durations: [String: TimeInterval] = [:]
        for segment in segments {
            durations[segment.event.stage, default: 0] += segment.duration
        }
        let asleep = durations.filter { $0.key != "awake" }.reduce(0) { $0 + $1.value }
        let breakdown = SleepStageDescriptor.all
            .map { stage in
                "\(stage.title) \(DurationFormatters.detailed(durations[stage.stage] ?? 0))"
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
}

/// Vertical gradient shared by all outlines and connectors, defined in chart
/// y values. Each mark gets its own slice, so together they look like one
/// continuous gradient.
struct BorderGradient {
    /// Sorted from top to bottom (descending y), in chart y coordinates.
    let stops: [(y: Double, color: RGB)]

    /// The continuous gradient of all stages' border stops for an appearance.
    static func continuous(colorScheme: ColorScheme) -> BorderGradient {
        let stops = SleepStageDescriptor.all.reversed().flatMap { stage in
            SleepStagesChartPalette.borderStops(for: stage.stage, colorScheme: colorScheme).map { stop in
                (
                    y: stage.barEnd - stop.location * (stage.barEnd - stage.barStart),
                    color: stop.color
                )
            }
        }
        return BorderGradient(stops: stops)
    }

    /// Color at a chart y value, mixing between the bracketing stops.
    func color(at y: Double) -> RGB {
        for (upper, lower) in zip(stops, stops.dropFirst()) where y >= lower.y {
            guard y < upper.y else { return upper.color }
            return upper.color.mixed(with: lower.color, by: (upper.y - y) / (upper.y - lower.y))
        }
        return stops.last?.color ?? RGB(0x000000)
    }

    /// Gradient stops of the mark's slice between `top` and `bottom` (chart
    /// y values, top above bottom), sampling the continuous gradient.
    func gradientStops(from top: Double, to bottom: Double) -> [Gradient.Stop] {
        let height = top - bottom
        let inner = stops
            .filter { $0.y < top && $0.y > bottom }
            .map { Gradient.Stop(color: $0.color.color, location: (top - $0.y) / height) }
        return [Gradient.Stop(color: color(at: top).color, location: 0)]
            + inner
            + [Gradient.Stop(color: color(at: bottom).color, location: 1)]
    }

    /// Linear gradient of the mark's slice of the continuous gradient.
    func gradient(from top: Double, to bottom: Double) -> LinearGradient {
        LinearGradient(stops: gradientStops(from: top, to: bottom), startPoint: .top, endPoint: .bottom)
    }
}

/// A stage transition between two consecutive segments.
struct SleepTransition: Identifiable, Equatable {
    let date: Date
    let from: StageSegment
    let to: StageSegment

    var id: Date { to.id }
    var upper: StageSegment { from.level > to.level ? from : to }
    var lower: StageSegment { from.level > to.level ? to : from }
}

/// Concave corner between a connector and a bar edge.
struct SleepFillet: Identifiable, Equatable {
    let date: Date
    let segment: StageSegment
    let radius: CGFloat
    /// -1 — left of the connector, 1 — right.
    let horizontal: CGFloat
    /// -1 — above the edge, 1 — below (screen space).
    let vertical: CGFloat

    var id: String { "\(segment.id)-\(horizontal)" }
    var edge: Double {
        vertical > 0 ? segment.descriptor.barStart : segment.descriptor.barEnd
    }
}

/// Pinch to zoom, horizontal drag to scroll and double-tap to reset.
struct ZoomAndScroll: ViewModifier {
    let plotWidth: CGFloat
    let chart: SleepStagesChart

    func body(content: Content) -> some View {
        zoomable(
            content
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 5)
                        .onChanged { chart.scroll(by: $0.translation, plotWidth: plotWidth) }
                        .onEnded {
                            chart.endScroll(
                                translation: $0.translation,
                                predictedEnd: $0.predictedEndTranslation,
                                plotWidth: plotWidth
                            )
                        }
                )
        )
        .onTapGesture(count: 2, perform: chart.resetZoom)
    }

    @ViewBuilder
    private func zoomable(_ content: some View) -> some View {
        content.simultaneousGesture(
            MagnifyGesture()
                .onChanged { chart.zoom(by: $0.magnification, anchor: $0.startAnchor.x) }
                .onEnded { _ in chart.endZoom() }
        )
    }
}

/// Accessibility descriptor of the sleep stages chart: time and stage axes
/// plus one data series of the night's segments, so VoiceOver exposes the
/// segment series instead of only the summary label. A separate type because
/// the protocol is not main actor-isolated while `View` conformances are.
struct SleepStagesChartAccessibility: AXChartDescriptorRepresentable {
    let segments: [StageSegment]
    let nightStart: Date
    let nightEnd: Date
    let summary: String

    func makeChartDescriptor() -> AXChartDescriptor {
        let start = nightStart

        let xAxis = AXNumericDataAxisDescriptor(
            title: "Time",
            range: 0...nightEnd.timeIntervalSince(start),
            gridlinePositions: []
        ) { value in
            start.addingTimeInterval(value).formatted(date: .omitted, time: .shortened)
        }

        let yAxis = AXNumericDataAxisDescriptor(
            title: "Stage",
            range: 0...Double(SleepStageDescriptor.all.count - 1),
            gridlinePositions: SleepStageDescriptor.all.map(\.level)
        ) { value in
            SleepStageDescriptor.all.first { $0.level == value.rounded() }?.title ?? ""
        }

        let series = AXDataSeriesDescriptor(
            name: String(localized: "Last Night"),
            isContinuous: false,
            dataPoints: segments.map {
                .init(
                    x: $0.start.timeIntervalSince(start),
                    y: $0.level,
                    label: "\($0.descriptor.title), \(DurationFormatters.detailed($0.duration))"
                )
            }
        )

        return AXChartDescriptor(
            title: String(localized: "Sleep Stages"),
            summary: summary,
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [series]
        )
    }
}

extension StageSegment {
    var start: Date { event.startDate }
    var end: Date { event.endDate }
    var duration: TimeInterval { end.timeIntervalSince(start) }
}
