import Domain
import SwiftUI

/// The proportional sleep-stage timeline strip of the sleep detail
/// hero: one rounded-rect segment per stage event, laid out left to
/// right proportional to duration, with 2 pt gaps and end-cap radii on
/// the first and last segment (the HTML `#big-stages` geometry: 4 pt
/// end caps, 1.5 pt inner corners). Optional time ticks mark the
/// session start, the quarter positions and the end at 5 evenly spaced
/// positions clamped 12 pt from the edges. Tapping a segment reports it
/// (stage + time range) through `onInspect` for the inspection caption;
/// a horizontal drag beyond the 40 pt threshold navigates nights
/// through `onNavigate`. Renders nothing when there are no segments.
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

    /// A segment with its computed frame inside the strip.
    struct SegmentFrame: Equatable {
        let segment: Segment
        let frame: CGRect
    }

    let segments: [Segment]
    var showsTimeTicks = true
    var onInspect: ((Segment) -> Void)? = nil
    /// Night-change callback of a super-threshold horizontal drag (the
    /// HTML `#big-stages` overlay navigates nights on a > 40 px swipe).
    var onNavigate: ((ChartNavigationDirection) -> Void)? = nil

    /// Strip drawing height.
    static let stripHeight: CGFloat = 26

    /// The drawn height of the strip segments; the sleep detail page
    /// uses 44 pt (the HTML `#big-stages` strip), the dashboard mini
    /// keeps the default.
    var segmentHeight: CGFloat = Self.stripHeight

    /// Gap between adjacent segments.
    static let segmentGap: CGFloat = 2

    /// The end-cap corner radius of the first and last segment (the
    /// HTML `stageTimeline` `rx: 4`), a constant — not height-derived.
    static let endCapRadius: CGFloat = 4

    /// The inner-segment corner radius (the HTML `stageTimeline`
    /// `rx: 1.5`), a constant.
    static let innerSegmentRadius: CGFloat = 1.5

    /// The tick label zone beneath the strip (the HTML `stageTimeline`
    /// mounts `h + 16` px with the labels' baseline at `h + 13`).
    static let tickZoneHeight: CGFloat = 16

    /// The tick labels' edge clamp (the HTML tick `x` is clamped to
    /// `[12, W - 12]`).
    static let tickEdgeInset: CGFloat = 12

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

    /// The proportional frames of the segments inside `width`: 2 pt gaps
    /// between adjacent segments, end-cap radii on the first and last.
    /// The widths plus gaps always sum to `width`. Empty or zero-length
    /// input yields no frames.
    static func layout(
        segments: [Segment],
        width: CGFloat,
        height: CGFloat = Self.stripHeight
    ) -> [SegmentFrame] {
        guard
            isRenderable(segments),
            width > 0,
            let totalDuration = totalDuration(of: segments) else
        {
            return []
        }
        let usableWidth = width - segmentGap * CGFloat(max(segments.count - 1, 0))
        var frames: [SegmentFrame] = []
        var x: CGFloat = 0
        for segment in segments {
            let duration = segment.end.timeIntervalSince(segment.start)
            let segmentWidth = usableWidth * CGFloat(duration / totalDuration)
            frames.append(
                SegmentFrame(
                    segment: segment,
                    frame: CGRect(x: x, y: 0, width: segmentWidth, height: height)
                )
            )
            x += segmentWidth + segmentGap
        }
        return frames
    }

    /// The segment whose frame contains `x`, for tap-hit inspection.
    static func hitSegment(atX x: CGFloat, in frames: [SegmentFrame]) -> Segment? {
        frames.first { $0.frame.minX <= x && x < $0.frame.maxX }?.segment
    }

    /// The total drawn duration of the segments, or nil when empty.
    static func totalDuration(of segments: [Segment]) -> TimeInterval? {
        guard !segments.isEmpty else {
            return nil
        }
        return segments.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
    }

    var body: some View {
        if Self.isRenderable(segments) {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                let frames = Self.layout(
                    segments: segments,
                    width: geo.size.width,
                    height: segmentHeight
                )
                strip(frames: frames)
                    .frame(height: segmentHeight)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        SpatialTapGesture()
                            .onEnded { value in
                                if let segment = Self.hitSegment(atX: value.location.x, in: frames) {
                                    onInspect?(segment)
                                }
                            }
                    )
                    .simultaneousGesture(navigationDragGesture)
            }
            .frame(height: segmentHeight)
            if showsTimeTicks {
                tickLabels
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Sleep stages"))
        .accessibilityValue(ChartAccessibility.stageStripValue(segments: segments))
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

    /// The corner radii of the segment at `index` of `count`: 4 pt
    /// end-cap radii on the first and last segment, 1.5 pt rounded inner
    /// corners between (the HTML `stageTimeline` constants).
    static func cornerRadii(index: Int, count: Int) -> RectangleCornerRadii {
        let isFirst = index == 0
        let isLast = index == count - 1
        switch (isFirst, isLast) {
        case (true, true):
            return RectangleCornerRadii(
                topLeading: endCapRadius,
                bottomLeading: endCapRadius,
                bottomTrailing: endCapRadius,
                topTrailing: endCapRadius
            )
        case (true, false):
            return RectangleCornerRadii(
                topLeading: endCapRadius,
                bottomLeading: endCapRadius,
                bottomTrailing: innerSegmentRadius,
                topTrailing: innerSegmentRadius
            )
        case (false, true):
            return RectangleCornerRadii(
                topLeading: innerSegmentRadius,
                bottomLeading: innerSegmentRadius,
                bottomTrailing: endCapRadius,
                topTrailing: endCapRadius
            )
        case (false, false):
            return RectangleCornerRadii(
                topLeading: innerSegmentRadius,
                bottomLeading: innerSegmentRadius,
                bottomTrailing: innerSegmentRadius,
                topTrailing: innerSegmentRadius
            )
        }
    }

    private func strip(frames: [SegmentFrame]) -> some View {
        ForEach(frames.indices, id: \.self) { index in
            UnevenRoundedRectangle(
                cornerRadii: Self.cornerRadii(index: index, count: frames.count)
            )
            .fill(frames[index].segment.stage.color)
            .frame(width: frames[index].frame.width, height: frames[index].frame.height)
            .offset(x: frames[index].frame.minX, y: 0)
        }
    }

    /// The 5 time-tick labels at the quarter positions of the session
    /// span — the session start and end plus the real times at 25/50/75
    /// % — centered at each position and clamped `tickEdgeInset` from
    /// the edges (the HTML `stageTimeline` tick geometry). The mockup's
    /// literal "1:00/3:00/5:00" strings are design placeholders; the
    /// labels render the session's own quarter times so no time is
    /// fabricated.
    private var tickLabels: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                let dates = Self.tickDates(from: segments.first?.start, to: segments.last?.end)
                ForEach(Array(dates.enumerated()), id: \.offset) { index, date in
                    Text(DateFormatters.timeOfDay(date))
                        .font(VitalType.chartTick)
                        .monospacedDigit()
                        .foregroundStyle(VitalPalette.ink3)
                        .fixedSize()
                        .position(
                            x: tickLabelX(
                                fraction: CGFloat(index) / CGFloat(max(dates.count - 1, 1)),
                                availableWidth: geo.size.width
                            ),
                            y: Self.tickZoneHeight / 2
                        )
                }
            }
        }
        .frame(height: Self.tickZoneHeight)
    }

    /// The clamped center x of a tick label at `fraction` of the strip
    /// (the HTML `Math.min(Math.max(tx, 12), W - 12)` clamp).
    private func tickLabelX(fraction: CGFloat, availableWidth: CGFloat) -> CGFloat {
        let x = availableWidth * fraction
        return min(max(x, Self.tickEdgeInset), availableWidth - Self.tickEdgeInset)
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
}
