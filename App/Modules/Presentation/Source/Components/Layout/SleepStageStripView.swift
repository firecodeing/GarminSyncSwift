import Charts
import Domain
import SwiftUI

/// The proportional sleep-stage timeline strip of the sleep detail
/// hero, drawn as a native Swift Charts ranged-bar chart: one
/// `BarMark(xStart:xEnd:yStart:yEnd:)` per stage event on the session's
/// time domain, so segment widths are proportional to durations by the
/// framework's own scale — every bar a single solid stage color with a
/// 2 pt corner radius. Optional time ticks (the session start, the
/// quarter positions and the end) render as the chart's own x axis.
/// Tapping reports the segment (stage + time range) through `onInspect`
/// for the inspection caption; a horizontal drag beyond the 40 pt
/// threshold navigates nights through `onNavigate`. Renders nothing when
/// there are no segments.
struct SleepStageStripView: View {
    /// The sleep stages the strip draws, with their Vital palette colors.
    enum Stage: String, CaseIterable {
        case awake
        case light
        case rem
        case deep

        /// Maps the raw persisted stage values ("awake", "light", "rem",
        /// "deep") to a stage; any other raw value yields nil and its
        /// event is skipped.
        init?(rawStage: String) {
            self.init(rawValue: rawStage.lowercased())
        }

        var color: Color {
            switch self {
            case .awake:
                return VitalPalette.awake
            case .light:
                return VitalPalette.sleepLight
            case .rem:
                return VitalPalette.sleepRem
            case .deep:
                return VitalPalette.sleepDeep
            }
        }

        var localizedName: String {
            switch self {
            case .awake:
                return String(localized: "Awake")
            case .light:
                return String(localized: "Light")
            case .rem:
                return String(localized: "REM")
            case .deep:
                return String(localized: "Deep")
            }
        }
    }

    /// One proportional segment: a stage and its time range.
    struct Segment: Equatable {
        let stage: Stage
        let start: Date
        let end: Date
    }

    let segments: [Segment]
    var showsTimeTicks = true
    var onInspect: ((Segment) -> Void)? = nil
    /// Night-change callback of a super-threshold horizontal drag (the
    /// HTML `#big-stages` overlay navigates nights on a > 40 px swipe).
    var onNavigate: ((ChartNavigationDirection) -> Void)? = nil

    /// The chart frame's width, captured for the tap-hit fraction
    /// mapping.
    @State private var chartFrameWidth: CGFloat?

    /// Strip drawing height in tickless mode (the dashboard mini); with
    /// ticks the bar shares the chart frame with the axis label zone.
    static let stripHeight: CGFloat = 26

    /// The drawn height of the strip's bars; the sleep detail page
    /// uses 44 pt (the HTML `#big-stages` strip), the dashboard mini
    /// keeps the default.
    var segmentHeight: CGFloat = Self.stripHeight

    /// The strip's outer corner radius (the HTML `stageTimeline` 4 pt
    /// end-cap radius, applied to the whole strip).
    static let stripCornerRadius: CGFloat = 4

    /// The tick label zone beneath the strip (the HTML `stageTimeline`
    /// mounts `h + 16` px with the labels' baseline at `h + 13`).
    static let tickZoneHeight: CGFloat = 16

    /// Builds the strip's segments from persisted stage events, in
    /// ascending time order; events with an unknown stage or a
    /// non-positive duration are skipped.
    static func segments(from events: [MyDayStatsSnapshot.SleepStageEvent]) -> [Segment] {
        events
            .compactMap { event in
                guard
                    let stage = Stage(rawStage: event.stage),
                    event.endDate > event.startDate else
                {
                    return nil
                }
                return Segment(stage: stage, start: event.startDate, end: event.endDate)
            }
            .sorted { $0.start < $1.start }
    }

    /// Whether a segment list draws a strip.
    static func isRenderable(_ segments: [Segment]) -> Bool {
        guard let totalDuration = totalDuration(of: segments) else {
            return false
        }
        return totalDuration > 0
    }

    /// The total drawn duration of the segments, or nil when empty.
    static func totalDuration(of segments: [Segment]) -> TimeInterval? {
        guard !segments.isEmpty else {
            return nil
        }
        return segments.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
    }

    /// The segment at `fraction` (0...1) of the session span, for
    /// tap-hit inspection: the fraction maps to a time on the session's
    /// span, and the segment whose time range contains that time wins;
    /// nil when the fraction lands between segments (a data gap).
    static func hitSegment(atFraction fraction: Double, in segments: [Segment]) -> Segment? {
        guard
            let first = segments.first?.start,
            let last = segments.last?.end,
            last > first else
        {
            return nil
        }
        let clamped = min(max(fraction, 0), 1)
        let time = first.addingTimeInterval(clamped * last.timeIntervalSince(first))
        // The span is closed at its end: a fraction clamped to (or at) 1
        // lands on the last segment instead of falling past its exclusive
        // end; interior times keep the half-open [start, end) mapping.
        if clamped == 1 { return segments.last }
        return segments.first { $0.start <= time && time < $0.end }
    }

    var body: some View {
        if Self.isRenderable(segments) {
            content
        }
    }

    private var content: some View {
        chart
            .frame(height: chartHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "Sleep stages"))
            .accessibilityValue(ChartAccessibility.stageStripValue(segments: segments))
    }

    /// The chart frame height: the bar height plus the tick label zone
    /// beneath it when ticks are shown (the axis labels render inside
    /// the chart frame).
    private var chartHeight: CGFloat {
        segmentHeight + (showsTimeTicks ? Self.tickZoneHeight : 0)
    }

    private var chart: some View {
        Chart(segments, id: \.start) { segment in
            RectangleMark(
                xStart: .value("Start", segment.start),
                xEnd: .value("End", segment.end),
                yStart: .value("Bottom", 0),
                yEnd: .value("Top", 1)
            )
            .foregroundStyle(segment.stage.color)
        }
        .chartXScale(domain: xDomain)
        .chartYScale(domain: 0...1)
        .chartYAxis(.hidden)
        .chartXAxis {
            // The session-start / quarter / end time ticks as native
            // axis value labels; tickless (dashboard mini) mode renders
            // no axis content.
            if showsTimeTicks {
                let tickDates = Self.tickDates(from: segments.first?.start, to: segments.last?.end)
                AxisMarks(values: tickDates) { axisValue in
                    AxisValueLabel {
                        if let date = axisValue.as(Date.self) {
                            Text(DateFormatters.timeOfDay(date))
                                .font(VitalType.chartTick)
                                .monospacedDigit()
                                .foregroundStyle(VitalPalette.ink3)
                        }
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Self.stripCornerRadius))
        .contentShape(Rectangle())
        .gesture(
            SpatialTapGesture()
                .onEnded { value in
                    guard let width = chartFrameWidth, width > 0 else { return }
                    if let segment = Self.hitSegment(
                        atFraction: value.location.x / width,
                        in: segments
                    ) {
                        onInspect?(segment)
                    }
                }
        )
        .simultaneousGesture(navigationDragGesture)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            chartFrameWidth = newWidth
        }
    }

    /// The session's time domain: the first segment's start to the last
    /// segment's end — the bar widths are proportional on the
    /// framework's own scale.
    private var xDomain: ClosedRange<Date> {
        guard
            let first = segments.first?.start,
            let last = segments.last?.end,
            last > first else
        {
            let now = Date()
            return now...now.addingTimeInterval(1)
        }
        return first...last
    }

    /// The 5 tick dates of a session: the start, the quarter marks and
    /// the end. Nil inputs yield no dates.
    static func tickDates(from start: Date?, to end: Date?) -> [Date] {
        guard let start, let end, end > start else {
            return []
        }
        let span = end.timeIntervalSince(start)
        return [0.0, 0.25, 0.5, 0.75, 1.0].map {
            start.addingTimeInterval(span * $0)
        }
    }

    /// A horizontal drag beyond the shared 40 pt threshold navigates to
    /// the previous/next night; a tap or shorter drag never triggers
    /// navigation (the same threshold the chart selection overlay uses).
    private var navigationDragGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onEnded { value in
                guard let onNavigate else { return }
                if let direction = ChartSelectionOverlay.direction(translation: value.translation) {
                    onNavigate(direction)
                }
            }
    }
}
