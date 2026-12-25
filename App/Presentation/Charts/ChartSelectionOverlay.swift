import Charts
import Domain
import SwiftUI

/// The direction of a navigation-triggering horizontal drag.
enum ChartNavigationDirection {
    case previous
    case next
}

/// The shared touch-inspection overlay of the Vital charts (AC-A2): a
/// tap or sub-threshold drag selects the nearest point of the rendered
/// series and shows a tooltip with the point's value, context and time
/// near the finger; a horizontal drag beyond the 40 pt threshold
/// navigates (previous/next day, or the previous/next window of a
/// multi-day trend) instead of inspecting. The two gestures coexist by
/// threshold, never a mode switch. The overlay is visual only: it adds
/// no accessibility elements, never replaces the `ChartAccessibility`
/// VoiceOver summary, and transforms no chart data; the tooltip is
/// dismissed on release.
enum ChartSelectionOverlay {
    /// The horizontal-drag threshold separating navigation from
    /// inspection (direct manipulation — not disabled by reduced
    /// motion).
    static let navigationDragThreshold: CGFloat = 40

    /// Whether a horizontal drag translation crosses the navigation
    /// threshold: a drag navigates, a tap or sub-threshold drag
    /// inspects.
    static func isNavigationDrag(translation: CGSize) -> Bool {
        abs(translation.width) >= navigationDragThreshold
            && abs(translation.width) > abs(translation.height)
    }

    /// The navigation direction of a super-threshold drag: left drags
    /// forward (next), right drags backward (previous); nil for a
    /// sub-threshold or vertical drag.
    static func direction(translation: CGSize) -> ChartNavigationDirection? {
        guard isNavigationDrag(translation: translation) else {
            return nil
        }
        return translation.width < 0 ? .next : .previous
    }

    /// Maps a touch x within the overlay frame to the index of the
    /// nearest point of a `count`-point series, accounting for a left
    /// plot inset (the width the y-axis labels occupy). A touch at the
    /// same plot-space position resolves to the same point with or
    /// without the inset.
    static func selectedIndex(atX x: CGFloat, frame: CGRect, inset: CGFloat, count: Int) -> Int? {
        guard count > 0, frame.width > inset else {
            return nil
        }
        let plotWidth = frame.width - inset
        let plotX = x - frame.minX - inset
        let fraction = min(max(plotX / plotWidth, 0), 1)
        return Int((fraction * CGFloat(count - 1)).rounded())
    }
}

extension View {
    /// Applies the shared touch inspection to a chart (AC-A2): a tap or
    /// sub-threshold drag shows `label` for the nearest point of
    /// `points` near the finger and dismisses it on release; when
    /// `onNavigate` is provided, a horizontal drag beyond the 40 pt
    /// threshold calls it instead of inspecting. `inset` is the width
    /// any y-axis labels occupy on the left of the plot.
    func chartInspection(
        points: [ChartPoint],
        inset: CGFloat = 0,
        label: @escaping (ChartPoint) -> String,
        onNavigate: ((ChartNavigationDirection) -> Void)? = nil
    ) -> some View {
        modifier(ChartInspectionModifier(
            points: points,
            inset: inset,
            label: label,
            onNavigate: onNavigate
        ))
    }
}

/// The gesture and tooltip state behind `chartInspection`.
private struct ChartInspectionModifier: ViewModifier {
    let points: [ChartPoint]
    let inset: CGFloat
    let label: (ChartPoint) -> String
    let onNavigate: ((ChartNavigationDirection) -> Void)?

    @State private var tooltip: (text: String, x: CGFloat)?
    @State private var tooltipWidth: CGFloat = 0
    @State private var isNavigationDrag = false
    @State private var navigationDirection: ChartNavigationDirection?
    @State private var frame: CGRect = .zero

    func body(content: Content) -> some View {
        content
            .overlay {
                tooltipView
                    .allowsHitTesting(false)
            }
            .onGeometryChange(for: CGRect.self) { proxy in
                CGRect(origin: .zero, size: proxy.size)
            } action: { newFrame in
                frame = newFrame
            }
            .contentShape(Rectangle())
            .simultaneousGesture(inspectionGesture)
    }

    private var inspectionGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !points.isEmpty else { return }
                if
                    let direction = ChartSelectionOverlay.direction(translation: value.translation),
                    onNavigate != nil
                {
                    // A super-threshold horizontal drag navigates; it
                    // must not report an inspection.
                    isNavigationDrag = true
                    tooltip = nil
                    navigationDirection = direction
                    return
                }
                guard !isNavigationDrag else { return }
                inspect(atX: value.location.x)
            }
            .onEnded { _ in
                if isNavigationDrag, let direction = navigationDirection {
                    onNavigate?(direction)
                }
                // The tooltip is dismissed when the finger lifts.
                isNavigationDrag = false
                navigationDirection = nil
                tooltip = nil
            }
    }

    /// Selects the nearest point under `x` and shows its tooltip.
    private func inspect(atX x: CGFloat) {
        guard
            let index = ChartSelectionOverlay.selectedIndex(
                atX: x,
                frame: frame,
                inset: inset,
                count: points.count
            ),
            points.indices.contains(index) else
        {
            return
        }
        tooltip = (label(points[index]), x)
    }

    @ViewBuilder
    private var tooltipView: some View {
        if let tooltip {
            Text(tooltip.text)
                .font(VitalType.chartTooltip)
                .monospacedDigit()
                .foregroundStyle(VitalPalette.porcelain)
                .fixedSize()
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.width
                } action: { newWidth in
                    tooltipWidth = newWidth
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                // The HTML `.chart-tip`: an ink pill on porcelain text
                // with an 8 pt radius and no border, centered on the
                // inspected point's fraction of the width, clamped to
                // the 10-90% band and kept fully inside the chart frame.
                .background(VitalPalette.ink, in: RoundedRectangle(cornerRadius: 8))
                .frame(maxWidth: .infinity, alignment: .leading)
                .offset(x: tooltipOffsetX(centerX: tooltip.x), y: -6)
                .accessibilityHidden(true)
        }
    }

    /// The tooltip pill's leading offset: its center sits on the touch
    /// x clamped to the HTML 10-90% band, then the pill is kept fully
    /// inside the chart frame.
    private func tooltipOffsetX(centerX: CGFloat) -> CGFloat {
        let center = min(
            max(centerX, frame.width * 0.1),
            max(frame.width * 0.9, frame.width * 0.1)
        )
        let offset = center - (tooltipWidth + 16) / 2
        let maxOffset = max(frame.width - tooltipWidth - 16 - 4, 0)
        return min(max(offset, 4), maxOffset)
    }
}
