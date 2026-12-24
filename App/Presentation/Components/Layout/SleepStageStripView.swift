import Domain
import SwiftUI

/// The proportional sleep-stage timeline strip of the sleep detail
/// hero: one rounded-rect segment per stage event, laid out left to
/// right proportional to duration, with 2 pt gaps and end-cap radii on
/// the first and last segment. Optional time ticks mark the session
/// start, midnight and end. Tapping a segment reports it (stage + time
/// range) through `onInspect` for the inspection caption; the strip
/// keeps tap-to-inspect but has no pinch-zoom or drag. Renders nothing
/// when there are no segments.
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

    /// Strip drawing height.
    static let stripHeight: CGFloat = 26

    /// Gap between adjacent segments.
    static let segmentGap: CGFloat = 2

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
    static func layout(segments: [Segment], width: CGFloat) -> [SegmentFrame] {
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
                    frame: CGRect(x: x, y: 0, width: segmentWidth, height: stripHeight)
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
                let frames = Self.layout(segments: segments, width: geo.size.width)
                ZStack(alignment: .topLeading) {
                    strip(frames: frames)
                    if showsTimeTicks {
                        midnightTick(frames: frames, width: geo.size.width)
                    }
                }
                .frame(height: Self.stripHeight)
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
            }
            .frame(height: 44)
            if showsTimeTicks {
                tickLabels
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Sleep stages"))
        .accessibilityValue(ChartAccessibility.stageStripValue(segments: segments))
    }

    /// The corner radii of the segment at `index` of `count`: end-cap
    /// radii on the first and last segment, square inner corners between.
    static func cornerRadii(index: Int, count: Int) -> RectangleCornerRadii {
        let cap = stripHeight / 2
        let isFirst = index == 0
        let isLast = index == count - 1
        switch (isFirst, isLast) {
        case (true, true):
            return RectangleCornerRadii(
                topLeading: cap,
                bottomLeading: cap,
                bottomTrailing: cap,
                topTrailing: cap
            )
        case (true, false):
            return RectangleCornerRadii(
                topLeading: cap,
                bottomLeading: cap,
                bottomTrailing: 0,
                topTrailing: 0
            )
        case (false, true):
            return RectangleCornerRadii(
                topLeading: 0,
                bottomLeading: 0,
                bottomTrailing: cap,
                topTrailing: cap
            )
        case (false, false):
            return RectangleCornerRadii(
                topLeading: 0,
                bottomLeading: 0,
                bottomTrailing: 0,
                topTrailing: 0
            )
        }
    }

    private func strip(frames: [SegmentFrame]) -> some View {
        ForEach(frames.indices, id: \.self) { index in
            UnevenRoundedRectangle(cornerRadii: Self.cornerRadii(index: index, count: frames.count))
                .fill(frames[index].segment.stage.color)
                .frame(width: frames[index].frame.width, height: frames[index].frame.height)
                .offset(x: frames[index].frame.minX, y: 0)
        }
    }

    /// A faint tick at midnight when it falls inside the session.
    @ViewBuilder
    private func midnightTick(frames: [SegmentFrame], width: CGFloat) -> some View {
        if let fraction = midnightFraction {
            Rectangle()
                .fill(VitalPalette.ink3.opacity(0.6))
                .frame(width: 1, height: Self.stripHeight)
                .offset(x: width * fraction)
        }
    }

    /// The midnight position as a fraction of the session span, when
    /// midnight falls strictly inside it.
    private var midnightFraction: Double? {
        guard
            let start = segments.first?.start,
            let end = segments.last?.end,
            end > start else
        {
            return nil
        }
        let calendar = Calendar.current
        guard let midnight = calendar.nextDate(
            after: start,
            matching: DateComponents(hour: 0, minute: 0),
            matchingPolicy: .nextTime
        ), midnight > start, midnight < end else {
            return nil
        }
        return midnight.timeIntervalSince(start) / end.timeIntervalSince(start)
    }

    private var tickLabels: some View {
        HStack {
            if let start = segments.first?.start {
                Text(start, style: .time)
                    .font(VitalType.caption)
                    .monospacedDigit()
                    .foregroundStyle(VitalPalette.ink3)
            }
            Spacer()
            if let end = segments.last?.end {
                Text(end, style: .time)
                    .font(VitalType.caption)
                    .monospacedDigit()
                    .foregroundStyle(VitalPalette.ink3)
            }
        }
    }
}
